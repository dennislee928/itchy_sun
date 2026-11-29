import assert from 'node:assert/strict';
import { test } from 'node:test';
import { addSample, emptyBaseline, forecast, hourOfWeek } from '../src/baseline.ts';
import { aggregate, hashClient, isLevel } from '../src/reports.ts';
import { TdxToken, tdxTarget } from '../src/tdx.ts';
import { isReportTarget } from '../src/venues.ts';

test('hourOfWeek uses Asia/Taipei', () => {
  // 2026-11-29 is a Sunday; 08:00Z = 16:00 Taipei → Sunday(6)*24+16
  assert.equal(hourOfWeek(new Date('2026-11-29T08:00:00Z')), 6 * 24 + 16);
  // 2026-11-29T16:30Z = Monday 00:30 Taipei → 0
  assert.equal(hourOfWeek(new Date('2026-11-29T16:30:00Z')), 0);
});

test('baseline running mean and forecast', () => {
  let b = emptyBaseline();
  const at = new Date('2026-11-29T08:00:00Z');
  b = addSample(b, at, 0.5);
  b = addSample(b, at, 0.7);
  const f = forecast(b, at, 2);
  assert.ok(Math.abs(f[0]! - 0.6) < 1e-9);
  assert.equal(f[1], null);
});

test('baseline window is capped', () => {
  let b = emptyBaseline();
  const at = new Date('2026-11-29T08:00:00Z');
  for (let i = 0; i < 10; i++) b = addSample(b, at, 0, 3);
  b = addSample(b, at, 1, 3);
  assert.ok(Math.abs(forecast(b, at, 1)[0]! - 1 / 3) < 1e-9);
});

test('report aggregation decays and expires', () => {
  const now = 10 * 3600_000;
  assert.equal(aggregate([], now), null);
  const r = aggregate(
    [
      { venue: 'v', level: 'busy', at: now - 60_000 },
      { venue: 'v', level: 'empty', at: now - 60 * 60_000 },
      { venue: 'v', level: 'empty', at: now - 3 * 3600_000 }, // too old
    ],
    now,
  )!;
  assert.equal(r.n, 2);
  assert.ok(r.ratio > 0.7, `recent busy dominates (${r.ratio})`);
  assert.ok(isLevel('ok') && !isLevel('meh'));
});

test('client hash is salted and stable', async () => {
  const a = await hashClient('1.2.3.4', 's1');
  assert.equal(a, await hashClient('1.2.3.4', 's1'));
  assert.notEqual(a, await hashClient('1.2.3.4', 's2'));
  assert.equal(a.length, 16);
});

test('tdx allow-list', () => {
  assert.equal(
    tdxTarget('/tdx/v2/Bus/EstimatedTimeOfArrival/City/Taipei/307', '?$top=5'),
    'https://tdx.transportdata.tw/api/basic/v2/Bus/EstimatedTimeOfArrival/City/Taipei/307?%24top=5&%24format=JSON',
  );
  assert.equal(tdxTarget('/tdx/v2/Admin/secret', ''), null);
  assert.equal(tdxTarget('/tdx/v2/Bus/Stop/../../x', ''), null);
});

test('tdx token caches and refreshes before expiry', async () => {
  let calls = 0;
  let t = 0;
  const fake = async () => {
    calls++;
    return new Response(JSON.stringify({ access_token: `tok${calls}`, expires_in: 3600 }), { status: 200 });
  };
  const tok = new TdxToken('id', 'secret', fake, () => t);
  const [a, b] = await Promise.all([tok.get(), tok.get()]);
  assert.equal(a, 'tok1');
  assert.equal(b, 'tok1');
  assert.equal(calls, 1);
  t = 3600_000 - 30_000; // within 60 s of expiry
  assert.equal(await tok.get(), 'tok2');
});

test('report targets: known venues and Google place ids only', () => {
  assert.ok(isReportTarget('tpe-shilin'));
  assert.ok(isReportTarget('place:ChIJN1t_tDeuEmsRUsoyG83frY4'));
  assert.ok(!isReportTarget('place:short'));
  assert.ok(!isReportTarget('place:../../etc'));
  assert.ok(!isReportTarget('tpe-nowhere'));
  assert.ok(!isReportTarget(42));
});
