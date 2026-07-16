# crypto_price_api

A Rails 8 API that serves cached cryptocurrency prices from CoinGecko, refreshed every minute
by a background job, with per-coin fallback when the upstream API fails.

| Endpoint | Purpose |
|---|---|
| `GET /prices/:symbol` | Latest cached price (`btc`, `eth`, `sol`, `doge`, `ada`) |
| `GET /stats/symbol_requests` | Requested symbols ranked by demand |
| `GET /up` | Health check |

**Start here:** [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — a guided walkthrough of every
design decision, written for developers new to the codebase.
[docs/PROMPT_LOG.md](docs/PROMPT_LOG.md) records how each decision was reached.

## Quick start

```bash
brew services start redis postgresql
bin/rails db:create db:migrate
bundle exec rspec          # 73 examples
bundle exec sidekiq        # terminal 1 — refresh + flush jobs (every minute)
bin/rails s                # terminal 2
curl localhost:3000/prices/btc
```

Requires the CoinGecko demo API key in Rails credentials as `coingecko_api_key`.
Sidekiq Web UI (development only): http://localhost:3000/sidekiq
