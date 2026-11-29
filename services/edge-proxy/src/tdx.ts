const TOKEN_URL = 'https://tdx.transportdata.tw/auth/realms/TDXConnect/protocol/openid-connect/token';
export const TDX_API = 'https://tdx.transportdata.tw/api/basic/';

type Fetch = (input: string, init?: RequestInit) => Promise<Response>;

/** Client-credentials token, refreshed 60 s before expiry; one in-flight fetch. */
export class TdxToken {
  private token: string | null = null;
  private expires = 0;
  private inflight: Promise<string> | null = null;

  private readonly id: string;
  private readonly secret: string;
  private readonly doFetch: Fetch;
  private readonly now: () => number;

  constructor(id: string, secret: string, doFetch: Fetch = fetch, now: () => number = Date.now) {
    this.id = id;
    this.secret = secret;
    this.doFetch = doFetch;
    this.now = now;
  }

  async get(): Promise<string> {
    if (this.token && this.now() < this.expires - 60_000) return this.token;
    this.inflight ??= this.refresh().finally(() => (this.inflight = null));
    return this.inflight;
  }

  private async refresh(): Promise<string> {
    const res = await this.doFetch(TOKEN_URL, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'client_credentials',
        client_id: this.id,
        client_secret: this.secret,
      }).toString(),
    });
    if (!res.ok) throw new Error(`TDX token HTTP ${res.status}`);
    const j = (await res.json()) as { access_token: string; expires_in: number };
    this.token = j.access_token;
    this.expires = this.now() + j.expires_in * 1000;
    return this.token;
  }
}

/** Only these TDX path prefixes may be proxied (keeps the proxy narrow). */
const ALLOWED = ['v2/Bus/EstimatedTimeOfArrival/', 'v2/Bus/Stop/', 'v2/Bike/Availability/', 'v2/Bike/Station/', 'v2/Rail/Metro/'];

export function tdxTarget(path: string, search: string): string | null {
  const p = path.replace(/^\/tdx\//, '');
  if (!ALLOWED.some((a) => p.startsWith(a)) || p.includes('..')) return null;
  const q = new URLSearchParams(search);
  if (!q.has('$format')) q.set('$format', 'JSON');
  return `${TDX_API}${p}?${q.toString()}`;
}
