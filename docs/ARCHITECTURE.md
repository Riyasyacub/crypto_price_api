# crypto_price_api — Architecture Guide

> **Audience:** junior developers. This document explains not just *what* the app does,
> but *why* each design choice was made. Read it top to bottom once, then use it as a reference.

## What this app does

A small Rails API that serves cryptocurrency prices:

- `GET /prices/:symbol` → the latest cached price for a coin (e.g. `btc`), with a `stale` flag.
- `GET /stats/symbol_requests` → which symbols people are asking for, ranked by request count.

Prices come from the [CoinGecko public API](https://docs.coingecko.com/), but **no user request
ever calls CoinGecko directly**. A background job fetches prices once a minute and stores them.
If CoinGecko is down, we simply keep serving the last price we got — that is the whole
fallback strategy, and it falls out of the design for free (explained below).

## The big picture

```
Client ──GET /prices/:symbol──▶ PricesController
                                  │ 1. count the request  (Redis HINCRBY — cheap, atomic)
                                  │ 2. read the price     (Redis → Postgres → 503)
                                  ▼
Sidekiq-cron (every minute) ──▶ PriceRefreshJob ──▶ CoinGecko::Client (one batched HTTP call)
                                  │ success: write Postgres + Redis
                                  │ failure: write NOTHING (old price stays = fallback)
Sidekiq-cron (every minute) ──▶ SymbolRequestFlushJob ──▶ move Redis counters into Postgres
```

## Design decisions (the "why")

*This section is filled in as each component is built. Current status: scaffold only.*

### Why two stores (Redis + Postgres)?

- **Redis** answers reads in microseconds — necessary at the ~10k req/sec target.
- **Postgres** is durable. If Redis restarts and loses its data, the read path falls back
  to the latest Postgres row and repairs Redis on the way out ("read-through repair").

### Why do price keys have no TTL?

Coming in Increment 3. Short version: staleness is *computed at read time* from the stored
`fetched_at`, so an expired-cache situation can never happen — the last known price is
always servable, which is exactly the fallback requirement.

## Repository layout

```
app/
  controllers/   thin HTTP layer — parse, delegate, render
  services/      all business logic lives here (PriceReader, PriceWriter, ...)
  jobs/          Sidekiq jobs — thin wrappers that call services under a lock
  models/        ActiveRecord models with query scopes
config/
  initializers/  crypto_symbols.rb (the supported list), redis.rb, sidekiq.rb
docs/            this file + PROMPT_LOG.md
spec/            RSpec tests, mirrors app/ structure
```

## Running locally

```bash
brew services start redis postgresql   # dependencies
bin/rails db:create db:migrate
bundle exec rspec                      # test suite
bundle exec sidekiq                    # terminal 1 — background jobs
bin/rails s                            # terminal 2 — API server
curl localhost:3000/prices/btc
```
