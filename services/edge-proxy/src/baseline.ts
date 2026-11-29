/** Hour-of-week index (0 = Monday 00:00) in Asia/Taipei (UTC+8, no DST). */
export function hourOfWeek(at: Date): number {
  const t = new Date(at.getTime() + 8 * 3600_000);
  const dow = (t.getUTCDay() + 6) % 7; // Monday = 0
  return dow * 24 + t.getUTCHours();
}

/** Running mean occupancy ratio per hour-of-week (168 slots). */
export interface Baseline {
  mean: number[];
  n: number[];
}

export const emptyBaseline = (): Baseline => ({ mean: Array(168).fill(0), n: Array(168).fill(0) });

/**
 * Adds a sample. The effective window is capped at [maxN] samples so the
 * baseline tracks seasonal change (≈ 20 weeks × 60 samples/h would be too
 * sticky otherwise).
 */
export function addSample(b: Baseline, at: Date, ratio: number, maxN = 600): Baseline {
  const i = hourOfWeek(at);
  const mean = b.mean.slice();
  const n = b.n.slice();
  const k = Math.min(n[i]! + 1, maxN);
  mean[i] = mean[i]! + (ratio - mean[i]!) / k;
  n[i] = k;
  return { mean, n };
}

/** Expected ratio for the next [hours] hours starting at [from]; null if unseen. */
export function forecast(b: Baseline, from: Date, hours: number): Array<number | null> {
  const out: Array<number | null> = [];
  for (let h = 0; h < hours; h++) {
    const i = hourOfWeek(new Date(from.getTime() + h * 3600_000));
    out.push(b.n[i]! > 0 ? b.mean[i]! : null);
  }
  return out;
}
