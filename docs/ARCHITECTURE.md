# crypto_price_api — Architecture Guide

> **Audience:** junior developers. This document explains not just *what* the app does,
> but *why* each design choice was made. Read it top to bottom once, then use it as a reference.

## What this app does

A small Rails API that serves cryptocurrency prices:

- `GET /prices/:symbol` → the latest cached price for a coin (e.g. `btc`).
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

Most caches expire entries so stale data disappears. We do the opposite, on purpose.

The requirement is: *"if CoinGecko fails, keep serving the last known price."* If the cache
key expired after N minutes, a long CoinGecko outage would empty the cache and we'd have
nothing to serve. Instead:

- `price:<symbol>` lives **forever** (`TTL = -1`). A failed refresh simply writes nothing,
  so the previous value keeps serving. Fallback costs zero extra code.
- The response includes `fetched_at`, so clients always know how old the price is and can
  apply their own freshness policy. (An explicit `stale` flag was considered and deliberately
  dropped — see PROMPT_LOG prompt 13.)

### Why the writer is batch-shaped

`PriceWriter.call(prices, fetched_at:)` takes ALL fetched prices at once and issues exactly
**one** multi-row `INSERT` (Rails' built-in `insert_all!` — no gem needed) plus **one**
pipelined Redis round-trip for every `HSET`. Writing per-symbol in a loop would be the classic
N+1 write pattern: harmless at 5 symbols, painful at 500. Note `insert_all!` skips model
validations/callbacks; that's acceptable because the data comes from our own parser and the
table's NOT NULL constraints are the backstop.

### The read path (`PriceReader`)

```
PriceReader.call("btc")
  ├─ PriceCache.read → Redis HGETALL price:btc     (hot path: ~0 SQL queries, microseconds)
  ├─ miss? → Price.latest_for("btc")               (cold start only, e.g. after Redis restart)
  │            └─ found → PriceCache.write          ("read-through repair": next read is hot again)
  └─ still nothing → nil                            (controller renders 503 price_unavailable)
```

`PriceCache` is the *only* class that knows the Redis key layout (`price:<symbol>`, hash of
`price_usd` + `fetched_at`). Writer and reader both delegate to it — one source of truth (DRY).

### How request counting survives 10k req/sec (and crashes)

Writing a Postgres row per request would melt the database. Instead:

1. **Per request:** one Redis `HINCRBY symbol_requests:live <symbol> 1`. Atomic, microseconds,
   no locks needed — Redis executes commands single-threaded.
2. **Once a minute** (`SymbolRequestFlushJob`), the live hash is `RENAME`d to a staging key
   (`symbol_requests:draining:<uuid>`). RENAME is atomic: requests arriving mid-flush land in
   a *brand-new* live hash — nothing is ever lost to a race.
3. Every staging key found by `SCAN` is applied to Postgres in **one** statement:
   `upsert_all` with `count = symbol_request_stats.count + EXCLUDED.count` (add, never overwrite).
4. The staging key is deleted only **after** the upsert succeeds. If the worker dies between
   rename and delete, the orphaned staging key just sits there and the next flush drains it —
   crash recovery with zero extra machinery.

Why is `ON CONFLICT` addition race-safe? Because the increment happens *inside* the database
(`count = count + EXCLUDED.count` is evaluated by Postgres under row locking), not read-modify-write
in Ruby. Both flush jobs are also wrapped in `RedisLock` so they don't overlap to begin with.

### Why prices are BigDecimal, never Float

`0.1` cannot be represented exactly in binary floating point. For money, that drift is a bug.
Prices stay `BigDecimal` end to end: CoinGecko JSON → `BigDecimal(usd.to_s)` → Postgres
`decimal(20,8)` → Redis as a plain decimal string (`to_s("F")`) → back to `BigDecimal` on read.
The API renders the price as a JSON **string** for the same reason.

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
