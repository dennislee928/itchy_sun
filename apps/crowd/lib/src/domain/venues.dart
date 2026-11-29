class Venue {
  const Venue({
    required this.id,
    required this.name,
    required this.url,
    required this.scrapable,
  });
  final String id;
  final String name;
  final String url;

  /// false: the page renders counts with JS, so only proxy/reports apply.
  final bool scrapable;
}

/// Keep in sync with services/edge-proxy/src/venues.ts.
const venues = [
  Venue(
    id: 'tpe-shilin',
    name: '士林運動中心',
    url: 'https://www.slsc-taipei.org/',
    scrapable: true,
  ),
  Venue(
    id: 'tpe-daan',
    name: '大安運動中心',
    url: 'https://www.daansports.com.tw/zh_TW/onsitenum',
    scrapable: false,
  ),
  Venue(
    id: 'tpe-zhongzheng',
    name: '中正運動中心',
    url: 'https://www.tpejjsports.com.tw/zh-TW/onsitenum',
    scrapable: true,
  ),
];

Venue? venueById(String id) => venues.where((v) => v.id == id).firstOrNull;
