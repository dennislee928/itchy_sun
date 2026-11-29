# Spike A1: venue crowd data and TDX access

**Status:** partially feasible. Real-time counts can be read for *some* public sports centers. TDX works only through a server-side proxy. Partnerships are still the path to reliable data.

## Findings (checked 2026-11-29, ~16:00 Taipei)
| Venue site | Result | Notes |
|---|---|---|
| 士林 `slsc-taipei.org` (homepage) | ✅ live, server-rendered | `<li id="data1">健身房<span class="number">55</span>人 / 容納100人</li>`, pool 46/200 |
| 大安 `daansports.com.tw/zh_TW/onsitenum` | ⚠️ JS-gated shell (2 KB, no counts in HTML) | Needs a headless browser or the operator's endpoint, so it isn't scraped |
| 中正 `tpejjsports.com.tw/zh-TW/onsitenum` | ❌ no response from this network | A May 2024 snapshot showed "每分鐘更新一次" |
| data.gov.tw | ❌ no real-time dataset | Only yearly CSVs (venue list, monthly visitor statistics) |

- `robots.txt` (Daan) blocks only specific crawlers (GPTBot, SemrushBot…). There's no general disallow. **The terms of use are not published on the pages**, so treat scraping as tolerated at best.
- Polite policy in code: at most one fetch per venue per minute *from the proxy* (cached for all users), an identifying generic User-Agent, and parse failures disable the venue instead of retrying hard.
- TDX: OIDC client-credentials token (20 req/min/IP on the token endpoint) and plan-based API quotas. The secret lives only in the Worker (`wrangler secret put`).

## Design consequences
1. **`services/edge-proxy`** (Cloudflare Worker): `/tdx/*` passthrough with a cached token and response caching, `/venues` (cron-scraped latest counts plus hourly baselines in KV), and `POST /reports` (1-tap crowd reports, IP-hashed rate limit, 2 h TTL).
2. **`apps/crowd`** also works without the proxy: *direct mode* fetches server-rendered venue pages on-device (only while open, at most once a minute) and builds a **local baseline** from its own samples. Commute ETA needs the proxy (TDX).
3. Parser: tag-strip, then `(<area>)(\d+)人 / 容[留納](\d+)人`. It covers both the Shilin and Daan text formats.

## Needs a person (not automated)
- [ ] Send the data-access request below to the Taipei Department of Sports (臺北市政府體育局) or the operating foundations. This is outward-facing, so it's the owner's call.
- [ ] Apply for a TDX member account; then `wrangler secret put TDX_CLIENT_ID` and `wrangler secret put TDX_CLIENT_SECRET`.
- [ ] Deploy the Worker (`wrangler deploy`) and set its URL in the app.

### Draft email (zh-TW)
> 主旨：詢問運動中心即時場館人數資料介接
>
> 您好，我正在開發一款非營利的個人通勤與運動規劃 App，希望在 App 中顯示各運動中心健身房與游泳池的即時人數，協助民眾錯開尖峰。
> 目前各中心網站已公開「中心場館人數（每分鐘更新）」。想請問是否有提供正式的資料介接方式（API／開放資料），或是否同意以每分鐘一次、經快取的方式讀取網頁公開數字？
> App 只會顯示人數與容留上限，並標註資料來源，不會蒐集任何使用者個資。謝謝！

## Effect on the score
A's C3 stays **2**, matching the ref's ↓2. Code is not the bottleneck; data access is.
