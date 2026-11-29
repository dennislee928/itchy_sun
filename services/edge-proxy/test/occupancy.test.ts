import assert from 'node:assert/strict';
import { test } from 'node:test';
import { parseOccupancy } from '../src/occupancy.ts';

const shilin = `<section id="sportinfo"><div class="sportframe clearfix"><ul>
<li>中心場館人數 :</li>
<li id="data1">健身房<span class="number">55</span>人 / 容納100人</li>
<li id="data2">游泳池<span class="number">46</span>人 / 容納200人</li>
</ul></div></section>`;

test('parses Shilin markup', () => {
  assert.deepEqual(parseOccupancy(shilin), [
    { area: '健身房', count: 55, capacity: 100 },
    { area: '游泳池', count: 46, capacity: 200 },
  ]);
});

test('parses Daan text variant (容留, no spaces)', () => {
  const html = '<p>中心場館人數 : (每分鐘更新一次)</p><p>健身房37人/ 容留80人</p><p>游泳池46人/ 容留250人</p>';
  assert.deepEqual(parseOccupancy(html).map((a) => [a.area, a.count, a.capacity]), [
    ['健身房', 37, 80],
    ['游泳池', 46, 250],
  ]);
});

test('JS shell / unrelated page yields nothing', () => {
  assert.deepEqual(parseOccupancy('<script>var x="健身房1人 / 容納2人"</script><div>loading</div>'), []);
  assert.deepEqual(parseOccupancy('<p>健身房定型化契約(2020/2更新)</p>'), []);
});
