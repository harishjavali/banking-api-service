# Banking API Service

A simplified banking REST API built with Rails 8 (API-only) and PostgreSQL. Three endpoints:

| Method | Path | Purpose |
| --- | --- | --- |
| `POST` | `/api/v1/login` | Authenticate with email + PIN, receive a JWT |
| `GET`  | `/api/v1/balance` | Get the authenticated user's balance |
| `POST` | `/api/v1/deposits` | Deposit funds into the authenticated user's account |

Money is stored as integer cents with an explicit ISO 4217 currency on every row. Deposits are atomic and row-locked.

---

## Prerequisites

- **Ruby 3.3.11** (a `.ruby-version` file pins this; install via `rbenv install 3.3.11`)
- **Bundler** (`gem install bundler`)
- **PostgreSQL 14+** running locally on the default Unix socket. On macOS:
  ```
  brew install postgresql@18
  brew services start postgresql@18
  ```

## Setup

```bash
git clone <this-repo> banking-api-service
cd banking-api-service
bundle install
bin/rails db:create db:migrate db:seed
```

Seeds insert two users idempotently:

| Email | PIN | Starting balance |
| --- | --- | --- |
| `alice@example.com` | `1234` | $1,000.00 USD |
| `bob@example.com`   | `5678` | $500.00 USD |

Re-running `db:seed` is safe — existing users are left untouched (balances are never reset on re-seed).

## Running the server

```bash
bin/rails server          # listens on http://localhost:3000
```

Health check: `GET /up` returns `200` if boot succeeded.

## Running the tests

```bash
bundle exec rspec          # full suite (79 examples)
bundle exec rspec spec/requests   # request specs only
bundle exec rspec spec/services   # service-object specs only
```

The suite covers: model validations & DB-level guards, JWT round-trip & expiry, authentication happy/sad paths, deposit happy path + invalid amount + currency mismatch + auth failures + atomicity (rollback on DB error) + `lock!` invocation.

---

## API examples (curl)

Set base URL once:

```bash
BASE=http://localhost:3000/api/v1
```

### 1. Login

```bash
curl -s -X POST "$BASE/login" \
  -H 'Content-Type: application/json' \
  -d '{"email":"alice@example.com","pin":"1234"}'
```

Successful response:

```json
{
  "token": "eyJhbGciOi...",
  "user": {
    "id": 1,
    "email": "alice@example.com",
    "balance": { "amount": "1000.00", "currency": "USD" }
  }
}
```

Wrong PIN or unknown email returns `401`:

```json
{ "error": "Invalid email or PIN" }
```

The token is valid for **5 minutes**. Stash it:

```bash
TOKEN=$(curl -s -X POST "$BASE/login" -H 'Content-Type: application/json' \
  -d '{"email":"alice@example.com","pin":"1234"}' | jq -r .token)
```

### 2. Balance

```bash
curl -s "$BASE/balance" -H "Authorization: Bearer $TOKEN"
```

Response:

```json
{ "balance": { "amount": "1000.00", "currency": "USD" } }
```

### 3. Deposit

```bash
curl -s -X POST "$BASE/deposits" \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"amount":"50.00","currency":"USD"}'
```

Response:

```json
{
  "balance": { "amount": "1050.00", "currency": "USD" },
  "transaction": {
    "id": 1,
    "kind": "deposit",
    "amount": { "value": "50.00", "currency": "USD" },
    "balance_after": { "amount": "1050.00", "currency": "USD" },
    "created_at": "2026-05-12T22:30:00Z"
  }
}
```

Error responses (`{ "error": "..." }`):

| Status | When |
| --- | --- |
| `401` | Missing/invalid/expired JWT |
| `422` | Non-positive amount, non-numeric amount, unknown currency, currency mismatch with account, missing `amount` or `currency` |
| `500` | Unrecoverable DB error during the deposit transaction |

---

## Architecture overview

```
HTTP --> Api::V1::SessionsController -> Authentication::Authenticate -> User
                                       \--> JsonWebToken (HS256, 5-min exp)

HTTP --> Api::V1::BalancesController  -> User (via current_user)

HTTP --> Api::V1::DepositsController  -> Deposits::Create -> ApplicationRecord.transaction
                                                              \-- user.lock!
                                                              \-- Transaction.create!
                                                              \-- user.update!
```

- **Controllers** are skinny. They parse params, call a service object, and render JSON.
- **Service objects** (`app/services/`) return a small `Result` struct (`success?`, `user`, `transaction`, `error`, `status`). No exceptions-as-control-flow for expected validation failures.
- **Models** carry validations + monetize. DB-level check constraints back up the model validations (balance >= 0, amount > 0, currency length = 3).
- **Money** is stored as `*_cents` BIGINT plus a separate `*_currency` ISO 4217 column. Formatting respects each currency's exponent (USD → 2 decimals, JPY → 0).
- **Pessimistic locking** (`user.lock!`) is used inside the deposit transaction to serialize concurrent deposits to the same account.

### Auth flow

1. Client `POST /api/v1/login` with `{ email, pin }`.
2. `Authentication::Authenticate` looks the user up case-insensitively and calls `user.authenticate_pin(pin)` (provided by `has_secure_password :pin` + bcrypt).
3. On success, `JsonWebToken.encode({ sub: user.id })` returns an HS256-signed token with 5-minute `exp`.
4. Subsequent requests carry `Authorization: Bearer <token>`. `ApplicationController#authenticate_user!` decodes and sets `current_user`.

### JWT secret

`JsonWebToken#secret` resolves to:

1. `Rails.application.credentials.jwt_secret` if set (recommended for production).
2. Otherwise falls back to `Rails.application.secret_key_base`, which itself comes from encrypted credentials.

To set a dedicated JWT secret:

```bash
bin/rails credentials:edit
# add a line: jwt_secret: <openssl rand -hex 32 output>
```

### Single-currency policy (cross-border note)

Each user has a single account currency (Alice/Bob seed in USD). A deposit must match the account currency, otherwise `422` with `"Currency mismatch: account is USD, deposit was EUR"`. This avoids implicit FX conversion in v1. Multi-currency wallets are a clean future extension — the schema already carries currency on every transaction row, so introducing a `Wallet` table later is additive, not a rewrite.

---

## Assumptions

1. **One currency per user.** Mixing currencies in a single account requires an FX layer that's out of scope for a simplified system.
2. **JWT access tokens are short-lived (5 minutes), no refresh endpoint.** The user re-logs in on expiry. For real cross-border traffic you'd add a refresh-token endpoint or longer access tokens.
3. **PINs are 4-digit numeric strings.** Stored as bcrypt hashes via `has_secure_password :pin`. 4-digit PINs are weak against online brute force; in production you'd add rate limiting on `POST /login` (e.g., `rack-attack`).
4. **No transfer/withdrawal endpoints.** The `Transaction` model is a deposits-only ledger today; adding withdrawals would be an additional `kind` plus the negative-amount handling and overdraft policy.
5. **No CORS.** Server is meant to be called server-to-server or from `curl`/Postman. Add `rack-cors` if a browser frontend is needed.
6. **Audit trail is via the `transactions` table.** Each deposit writes one row including `balance_after_cents`, so we can reconstruct point-in-time balance for any past deposit.
7. **`User#balance_cents` is stored AND a per-row `balance_after_cents` snapshot is written.** Both are updated inside the same locked transaction, so they cannot diverge. We pay one extra column write for O(1) balance reads + full audit; worth it for banking.
8. **Postgres-level check constraints** (`balance_cents >= 0`, `amount_cents > 0`, `char_length(currency) = 3`) enforce invariants even if a future bug bypasses the service layer.

---

## Trimmed Rails 8 defaults

The Rails 8 generator includes Solid Queue / Solid Cache / Solid Cable, Kamal, Thruster, and `image_processing` by default. None of these are used by the three endpoints, so they're removed from the `Gemfile` and their generated config files (`config/cache.yml`, `config/queue.yml`, etc.) are deleted to keep the codebase minimal and the interview discussion surface small. Kept: `bootsnap`, `brakeman`, `bundler-audit`, `rubocop-rails-omakase`.

---

## Project layout

```
app/
  controllers/
    api/v1/
      balances_controller.rb
      deposits_controller.rb
      sessions_controller.rb
    application_controller.rb
  models/
    user.rb
    transaction.rb
  services/
    authentication/
      authenticate.rb
    deposits/
      create.rb
    json_web_token.rb
config/
  initializers/money.rb
  routes.rb
db/
  migrate/
    *_create_users.rb
    *_create_transactions.rb
  seeds.rb
spec/
  factories/
  models/
  requests/api/v1/
  services/
  support/
```
