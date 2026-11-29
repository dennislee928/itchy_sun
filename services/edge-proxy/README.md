# edge-proxy (Cloudflare Worker)

This Worker holds the secrets and shared caches that a mobile app must not hold itself.

| Route | Purpose |
|---|---|
| `GET /venues` | Live gym/pool counts for scrapable venues (60 s Cache API), 12 h baseline forecast, crowd-report estimate |
| `POST /reports` `{venue, level: empty\|ok\|busy}` | 1-tap crowd report. Rate limit: 1 per venue per 10 min per salted IP hash. Expires after 2 h |
| `GET /tdx/v2/...` | Allow-listed TDX passthrough (bus ETA/stops, bike availability/stations, metro). OIDC token cached; responses cached 20 s |
| cron `*/10 * * * *` | Samples live counts into the hour-of-week baselines in KV (stays within the KV free tier) |

```bash
npm ci && npm test && npx tsc --noEmit
npx wrangler kv namespace create CROWD    # put the id in wrangler.toml
npx wrangler secret put TDX_CLIENT_ID
npx wrangler secret put TDX_CLIENT_SECRET
npx wrangler secret put REPORT_SALT
npx wrangler deploy
```

See `docs/spikes/A1-venue-crowd-data.md` for data-access caveats.
