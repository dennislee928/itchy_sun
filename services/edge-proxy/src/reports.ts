export type Level = 'empty' | 'ok' | 'busy';

export interface Report {
  venue: string;
  level: Level;
  at: number; // epoch ms
}

const WEIGHT: Record<Level, number> = { empty: 0.2, ok: 0.55, busy: 0.9 };

/**
 * Time-decayed crowd estimate from 1-tap reports (half-life 20 min, ignore
 * reports older than 2 h). Returns null without recent reports.
 */
export function aggregate(reports: Report[], now: number): { ratio: number; n: number } | null {
  let w = 0;
  let sum = 0;
  let n = 0;
  for (const r of reports) {
    const age = now - r.at;
    if (age < 0 || age > 2 * 3600_000) continue;
    const decay = Math.pow(0.5, age / (20 * 60_000));
    w += decay;
    sum += decay * WEIGHT[r.level];
    n++;
  }
  return n === 0 ? null : { ratio: sum / w, n };
}

export function isLevel(x: unknown): x is Level {
  return x === 'empty' || x === 'ok' || x === 'busy';
}

/** Salted SHA-256 so raw IPs are never stored. */
export async function hashClient(ip: string, salt: string): Promise<string> {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`${salt}:${ip}`));
  return [...new Uint8Array(d)].slice(0, 8).map((b) => b.toString(16).padStart(2, '0')).join('');
}
