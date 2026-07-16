# Prompt Log

A chronological record of every user prompt in this project, and the reasoning behind it.
Newest entries at the bottom.

---

## 2026-07-16 — Session 1

### Prompt 1: Working instructions
> Record all prompts in a separate file; produce a junior-developer-friendly app document; self-descriptive code with minimal comments; enterprise best practices (DRY, N+1 awareness, 10k req/sec, heavy concurrency and race conditions); max 100 lines of code per prompt, review-gated; TDD with test cases listed in plain English for confirmation before specs; no unilateral decisions — ask questions first; code should read like an experienced developer wrote it.

**Why:** Establishes the working agreement for the whole project before any code exists — quality bar, review cadence, and documentation duties.

### Prompt 2: App definition
> Build a small Rails API that fetches cryptocurrency prices from the CoinGecko public API. `/prices/:symbol` returns the cached price for a given crypto symbol. A background job fetches the price every minute and stores it. If the external API fails, continue serving the last known price. Add unit tests for job logic, fallback logic, and caching behavior.

**Why:** Defines the product scope: a read-heavy cached price API with a resilient refresh pipeline.

### Prompt 3: Design decisions (via Q&A)
- Stack: **Ruby on Rails** (Rails 8.0.4, Ruby 3.4.1).
- Storage: **Redis cache + Postgres** — Redis serves hot reads; Postgres is the durable fallback source of truth.
- Jobs: **Sidekiq + sidekiq-cron** — Redis-backed, battle-tested, built-in cron.
- Symbols: **fixed configured list** (btc, eth, sol, doge, ada) — predictable CoinGecko load.
- Tests: **RSpec** (+ WebMock, factory_bot).
- Response: `{symbol, price_usd, fetched_at, stale}` — stale flag lets clients decide what to trust.
- Location: `~/personal/crypto_price_api`.

**Why:** Locked the architecture before code, per the "no unilateral decisions" rule.

### Prompt 4: Error semantics + symbol demand tracking
> 404 both, distinct codes is fine. I also want to store the requested symbols separately so that I can add them into the list based on the count of the requests.

**Why:** Chose clear REST semantics (404 `unsupported_symbol` / 503 `price_unavailable`) and added a new requirement: demand analytics for symbol promotion. Follow-up Q&A decided: count **all** requests (supported + unsupported), expose a read-only `GET /stats/symbol_requests` endpoint, count via Redis INCR + periodic flush to Postgres (no per-request DB writes at 10k req/sec).

### Prompt 5: Abuse guard + rate limiting
> Option 1 (count plausible tickers only) is fine — there will be a rate limiter too, right?

**Why:** Accepted the ticker-pattern guard (`/\A[a-z0-9\-]{1,30}\z/i`) so garbage input can't bloat the stats table, and requested rate limiting. Decided: **rack-attack, per-IP 100 req/min**, Redis-backed, 429 `{error:"rate_limited"}`.

### Prompt 6: Plan approval
> (Approved the implementation plan.)

**Why:** Green-lit the 9-increment TDD plan (each increment ≤100 hand-written lines, review-gated).

---

## 2026-07-17 — Session 1 (continued)

### Prompt 7: Increment 1 test cases approved
> yes

**Why:** Confirmed the 12 plain-English test cases for the Price model, `latest_for` query, and CryptoSymbols configuration, unblocking the spec-writing phase.

### Prompt 8: UUID primary keys
> make the id as uuid

**Why:** Switched primary keys from bigint to UUID (`pgcrypto` / `gen_random_uuid()`). Applied to the `prices` migration and set `primary_key_type: :uuid` as the generator default so all future tables follow suit. UUIDs avoid leaking row-count/ordering information through IDs and make future data merging/sharding safer.

### Prompt 9: Increment 2 approved, with partial acceptance
> yes, prefer partial acceptance

**Why:** Confirmed the CoinGecko client test cases, choosing **partial acceptance** over all-or-nothing: coins present in a response are updated, missing coins are skipped so their last known prices keep serving. Fallback becomes per-coin rather than per-batch.

### Prompt 10: Third-party API audit logging
> Add a new table called third_party_api_logs to record the request and response of all third-party API hits, so that we can debug if any issues exist. Add a common file for making requests — every request should be made from the methods in that file and logged in third_party_api_logs.

**Why:** Debuggability requirement. Decisions via Q&A: store **full** bodies (no truncation), logging is **best-effort** (a failed log write never breaks the API call), writes are **synchronous** (third-party calls only happen in cron jobs, never the hot web path). Security choice: request headers are never persisted — that's where API keys live. Result: `ThirdParty::HttpClient` is the single outbound gateway; `CoinGecko::Client` refactored through it.

### Prompt 11: CoinGecko demo API key
> Since I am using a demo account in CoinGecko, I have used the demo account's API key which is stored in secrets. I made the changes, add them too.

**Why:** CoinGecko's demo tier requires an `x-cg-demo-api-key` header. The key lives in encrypted Rails credentials (`Rails.application.credentials.coingecko_api_key`), never in code or logs (the gateway persists no headers). A regression spec asserts the header is sent.

### Prompt 12: Increment 3 approved
> yes, proceed

**Why:** Confirmed the PriceWriter/PriceReader test cases. Built with a `PriceCache` extraction so the Redis key layout has a single owner (DRY between the writer and the reader's cold-start repair).

### Prompt 13: Staleness challenged, N+1 writes challenged
> 1. Why is stale 5 minutes when 1 minute is the cron interval? 2. Won't PriceWriter.call create N INSERTs? Why can't we use ActiveRecord import for inserting all records at once?

**Why:** Two design reviews of Increment 3. Outcome: (1) the `stale` flag was **removed entirely** — the response carries `fetched_at` and clients apply their own freshness policy; (2) `PriceWriter` became **batch-shaped**: one `insert_all!` (built into Rails 6+, no activerecord-import gem needed) + one pipelined Redis round-trip for the whole batch, eliminating the N+1 write pattern.

### Prompt 14: Increment 4 approved
> commit and proceed to 4 along with tests

**Why:** Committed Increment 3 and confirmed the RedisLock + PriceRefreshJob test cases: token-checked distributed lock (TTL against deadlocks, Lua compare-and-delete against the stolen-lock bug) and a refresh job that never re-raises CoinGecko failures (a failed tick self-heals next minute; Sidekiq retries would stack against a rate-limited API).

### Prompt 15: Increment 5 approved
> yes, proceed

**Why:** Confirmed the PricesController test cases: exact JSON contract (price as string), case-insensitive symbols, 404/503 semantics, demand counting on every meaningful response (200/404/503), ticker-pattern guard, and the zero-SQL hot-path guarantee asserted at the request-spec level.

### Prompt 16: Increment 6 approved
> commit and proceed

**Why:** Confirmed the counter-flush test cases: RENAME-to-staging (atomic, lossless under concurrent increments), single-statement upsert-increment, crash recovery via orphaned staging keys, locked flush job.

### Prompt 17: Increment 7 approved
> commit and proceed

**Why:** Confirmed the stats endpoint + cron wiring test cases. Documented behavior: `/stats/symbol_requests` reads Postgres only, so counts lag the live Redis hash by up to one minute.

### Prompt 18: Sidekiq Web UI
> do the sidekiq webUI too

**Why:** Mounted `Sidekiq::Web` (with `sidekiq/cron/web`) at `/sidekiq`, **development only** — it exposes job internals and must not ship unauthenticated in production. API-only mode strips session middleware, so cookies + cookie sessions are re-added in `development.rb` just for this.

### Prompt 19: Increment 8 approved
> commit and proceed

**Why:** Confirmed the final increment: rack-attack per-IP throttling (Redis-backed so all processes share limits, health check safelisted) and the thread-hammer integration spec proving increment/flush conservation (8 threads × 250 increments concurrent with flushes → exactly 2000 in Postgres). Fixes along the way: rack-attack's store is an `ActiveSupport::Cache::RedisCacheStore` (a raw ConnectionPool lacks `#increment`), and initializers load alphabetically so `REDIS_URL` was pulled into its own alphabetically-first file.

### Prompt 20: Initializer naming
> why 00_redis.rb? Instead create a new file with alphabetically first character and add the redis url there.

**Why:** Preferred a dedicated, letter-named file over the `00_` prefix convention. `config/initializers/a_redis_url.rb` defines only `REDIS_URL`; every later initializer (`rack_attack.rb`, `redis.rb`, `sidekiq.rb`) consumes it. Load order: a_redis_url → rack_attack → redis (pool) → sidekiq.

### Prompt 21: Live end-to-end run
> yes, run it / run from first

**Why:** Ran the full stack against the real CoinGecko API. Verified: live prices cached and served, 404/503/guard semantics, demand counters flushed to Postgres and ranked by `/stats/symbol_requests`, one `third_party_api_logs` row per real CoinGecko hit, and the cold-start fallback (Redis wiped → price served from Postgres → Redis repaired).

### Prompt 22: Scheduler boot ArgumentError
> I changed the version of connection pool in gemfile and it worked now. Check from your side once.

**Why:** Sidekiq's two scheduler threads crashed at boot with `ArgumentError: wrong number of arguments (given 1, expected 0)` (context "scheduler", empty backtrace), which delayed cron ticks. It was a gem-level incompatibility, not our code: re-resolving the bundle (connection_pool pinned `~> 2.4` → 2.5.5, sidekiq 7.3.9 → 7.3.10) eliminated it. Verified clean boot, both cron jobs firing every minute, 73/73 specs green.

### Prompt 23: Restore sidekiq-cron range
> restore it to ~> 2.0 and commit everything

**Why:** The sidekiq-cron `~> 2.3.0` pin had been a diagnostic downgrade, not the fix — restored to `~> 2.0` (resolves 2.4.0) and re-verified: 0 boot warnings, cron ticking, full suite green.
