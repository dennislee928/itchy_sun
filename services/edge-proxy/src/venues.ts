export interface Venue {
  id: string;
  name: string;
  url: string;
  /** false: page is JS-rendered, counts are not in the HTML. */
  scrapable: boolean;
}

/** Keep in sync with apps/crowd/lib/src/domain/venues.dart. */
export const VENUES: Venue[] = [
  { id: 'tpe-shilin', name: '士林運動中心', url: 'https://www.slsc-taipei.org/', scrapable: true },
  { id: 'tpe-daan', name: '大安運動中心', url: 'https://www.daansports.com.tw/zh_TW/onsitenum', scrapable: false },
  { id: 'tpe-zhongzheng', name: '中正運動中心', url: 'https://www.tpejjsports.com.tw/zh-TW/onsitenum', scrapable: true },
];

/** Google Places ids (`place:<id>`) can collect crowd reports too. */
const PLACE_ID = /^place:[A-Za-z0-9_-]{10,256}$/;

export function isReportTarget(id: unknown): id is string {
  return typeof id === 'string' && (VENUES.some((v) => v.id === id) || PLACE_ID.test(id));
}
