import { addSample, emptyBaseline, forecast, type Baseline } from './baseline.ts';
import { parseOccupancy, type AreaCount } from './occupancy.ts';
import { aggregate, hashClient, isLevel, type Report } from './reports.ts';
import { TdxToken, tdxTarget } from './tdx.ts';
import { isReportTarget, VENUES, type Venue } from './venues.ts';

export interface Env {
  CROWD: KVNamespace;
  TDX_CLIENT_ID?: string;
  TDX_CLIENT_SECRET?: string;
  REPORT_SALT?: string;
}

const UA = 'itch-crowd/0.1 (+https://github.com/dennislee928/itchy_sun)';
let token: TdxToken | null = null;

const json = (body: unknown, status = 200, maxAge = 0) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': maxAge > 0 ? `public, max-age=${maxAge}` : 'no-store',
      'access-control-allow-origin': '*',
    },
  });

interface Live {
  at: number;
  areas: AreaCount[];
}

async function fetchLive(v: Venue, ctx: ExecutionContext): Promise<Live | null> {
  if (!v.scrapable) return null;
  const cache = caches.default;
  const key = new Request(`https://cache.internal/live/${v.id}`);
  const hit = await cache.match(key);
  if (hit) return (await hit.json()) as Live;
  try {
    const res = await fetch(v.url, { headers: { 'user-agent': UA, accept: 'text/html' }, cf: { cacheTtl: 60 } });
    if (!res.ok) return null;
    const areas = parseOccupancy(await res.text());
    if (areas.length === 0) return null;
    const live: Live = { at: Date.now(), areas };
    ctx.waitUntil(cache.put(key, json(live, 200, 60)));
    return live;
  } catch {
    return null;
  }
}

const baselineKey = (id: string) => `baseline:${id}`;
type VenueBaseline = Record<string, Baseline>;

async function loadBaseline(env: Env, id: string): Promise<VenueBaseline> {
  return ((await env.CROWD.get(baselineKey(id), 'json')) as VenueBaseline | null) ?? {};
}

async function loadReports(env: Env, id: string): Promise<Report[]> {
  return ((await env.CROWD.get(`reports:${id}`, 'json')) as Report[] | null) ?? [];
}

async function venues(env: Env, ctx: ExecutionContext): Promise<Response> {
  const now = Date.now();
  const out = await Promise.all(
    VENUES.map(async (v) => {
      const [live, base, reports] = await Promise.all([fetchLive(v, ctx), loadBaseline(env, v.id), loadReports(env, v.id)]);
      return {
        id: v.id,
        name: v.name,
        scrapable: v.scrapable,
        live,
        reports: aggregate(reports, now),
        forecast: Object.fromEntries(Object.entries(base).map(([area, b]) => [area, forecast(b, new Date(now), 12)])),
      };
    }),
  );
  return json({ at: now, venues: out }, 200, 30);
}

async function postReport(req: Request, env: Env): Promise<Response> {
  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return json({ error: 'invalid json' }, 400);
  }
  const { venue, level } = (body ?? {}) as { venue?: unknown; level?: unknown };
  if (!isReportTarget(venue) || !isLevel(level)) {
    return json({ error: 'venue/level' }, 400);
  }
  const ip = req.headers.get('cf-connecting-ip') ?? 'unknown';
  const who = await hashClient(ip, env.REPORT_SALT ?? 'dev-salt');
  const rl = `rl:${who}:${venue}`;
  if (await env.CROWD.get(rl)) return json({ error: 'too many reports, try again in 10 min' }, 429);
  const now = Date.now();
  const recent = (await loadReports(env, venue)).filter((r) => now - r.at < 2 * 3600_000).slice(-200);
  recent.push({ venue, level, at: now });
  await Promise.all([
    env.CROWD.put(`reports:${venue}`, JSON.stringify(recent), { expirationTtl: 7200 }),
    env.CROWD.put(rl, '1', { expirationTtl: 600 }),
  ]);
  return json({ ok: true, estimate: aggregate(recent, now) }, 201);
}

/** GET /reports?ids=a,b — current report estimate per id (max 60). */
async function getReports(req: Request, env: Env): Promise<Response> {
  const ids = [...new Set((new URL(req.url).searchParams.get('ids') ?? '').split(',').filter(isReportTarget))].slice(0, 60);
  const now = Date.now();
  const out: Record<string, { ratio: number; n: number }> = {};
  await Promise.all(
    ids.map(async (id) => {
      const a = aggregate(await loadReports(env, id), now);
      if (a) out[id] = a;
    }),
  );
  return json({ at: now, reports: out }, 200, 30);
}

async function tdx(req: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
  if (!env.TDX_CLIENT_ID || !env.TDX_CLIENT_SECRET) return json({ error: 'TDX not configured' }, 503);
  const u = new URL(req.url);
  const target = tdxTarget(u.pathname, u.search);
  if (!target) return json({ error: 'path not allowed' }, 404);
  const cache = caches.default;
  const key = new Request(`https://cache.internal/tdx/${encodeURIComponent(target)}`);
  const hit = await cache.match(key);
  if (hit) return hit;
  token ??= new TdxToken(env.TDX_CLIENT_ID, env.TDX_CLIENT_SECRET);
  const res = await fetch(target, {
    headers: { authorization: `Bearer ${await token.get()}`, 'accept-encoding': 'gzip', 'user-agent': UA },
  });
  const out = new Response(res.body, {
    status: res.status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'public, max-age=20', 'access-control-allow-origin': '*' },
  });
  if (res.ok) ctx.waitUntil(cache.put(key, out.clone()));
  return out;
}

export default {
  async fetch(req: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const { pathname } = new URL(req.url);
    if (req.method === 'GET' && pathname === '/health') return json({ ok: true });
    if (req.method === 'GET' && pathname === '/venues') return venues(env, ctx);
    if (req.method === 'POST' && pathname === '/reports') return postReport(req, env);
    if (req.method === 'GET' && pathname === '/reports') return getReports(req, env);
    if (req.method === 'GET' && pathname.startsWith('/tdx/')) return tdx(req, env, ctx);
    return json({ error: 'not found' }, 404);
  },

  /** Every 10 min: sample live counts into the hour-of-week baseline. */
  async scheduled(_c: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    const now = new Date();
    await Promise.all(
      VENUES.filter((v) => v.scrapable).map(async (v) => {
        const live = await fetchLive(v, ctx);
        if (!live) return;
        const base = await loadBaseline(env, v.id);
        for (const a of live.areas) {
          base[a.area] = addSample(base[a.area] ?? emptyBaseline(), now, a.count / a.capacity);
        }
        await env.CROWD.put(baselineKey(v.id), JSON.stringify(base));
      }),
    );
  },
} satisfies ExportedHandler<Env>;
