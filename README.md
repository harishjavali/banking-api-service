# Banking API Service

A simplified banking REST API built with Rails 8 (API-only) and PostgreSQL. Three endpoints:

| Method | Path | Purpose |
| --- | --- | --- |
| `POST` | `/api/v1/login` | Authenticate with email + PIN, receive a JWT |
| `GET`  | `/api/v1/balance` | Get the authenticated user's balance |
| `POST` | `/api/v1/deposits` | Deposit funds into the authenticated user's account |
| `POST` | `/api/v1/withdrawals` | Withdraw funds from the authenticated user's account |
| `POST` | `/api/v1/transfers` | Send money from the authenticated user's account to another user |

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

Seeds insert seven users idempotently — five USD accounts and two INR accounts, chosen to demo every error path in the API surface:

| Email | PIN | Starting balance | Demo role |
| --- | --- | --- | --- |
| `alice@example.com`   | `1234` | $1,000.00 USD   | Primary happy-path user |
| `bob@example.com`     | `5678` | $500.00 USD     | Transfer recipient |
| `charlie@example.com` | `1111` | $750.00 USD     | Mid-balance USD user |
| `dave@example.com`    | `2222` | $0.00 USD       | Triggers `422 Insufficient balance` |
| `erin@example.com`    | `3333` | $10,000.00 USD  | Big sender for larger transfers |
| `raj@example.com`     | `4444` | ₹50,000.00 INR  | Triggers `422 Currency mismatch` when a USD user transfers to him |
| `priya@example.com`   | `6666` | ₹100,000.00 INR | Lets you demo a successful INR → INR transfer |

Re-running `db:seed` is safe — existing users are left untouched (balances are never reset on re-seed). `balance_cents` in `db/seeds.rb` is the **subunit** of each currency per ISO 4217 (cents for USD, paise for INR), not literal US cents.

## Running the server

```bash
bin/rails server          # listens on http://localhost:3000
```

Health check: `GET /up` returns `200` if boot succeeded.

## Running the tests

The suite is **RSpec + FactoryBot + Shoulda Matchers**. 79 examples covering:

- **Models** (`spec/models/`) — validations, DB-level CHECK constraints, money-rails integration, email normalization, `authenticate_pin`.
- **Services** (`spec/services/`) — JWT round-trip / expiry / tamper detection, authentication happy/sad paths, deposit atomicity, `lock!` invocation, rollback on DB error.
- **Requests** (`spec/requests/api/v1/`) — end-to-end HTTP flow per endpoint, all four error categories (`401`, `422`, `500`, missing-token).

### One-time setup

```bash
bundle install
bin/rails db:create db:migrate           # development DB
RAILS_ENV=test bin/rails db:schema:load  # test DB (only the first time)
```

### Common commands

```bash
# Full suite (progress-dot output by default).
bundle exec rspec

# A single directory.
bundle exec rspec spec/models
bundle exec rspec spec/services
bundle exec rspec spec/requests

# A single file.
bundle exec rspec spec/requests/api/v1/deposits_spec.rb

# A single example by description (substring match on `it "..."`).
bundle exec rspec spec/requests/api/v1/deposits_spec.rb -e "credits the balance"

# A single example by line number.
bundle exec rspec spec/requests/api/v1/deposits_spec.rb:14

# Verbose output with every example name printed.
bundle exec rspec --format documentation

# Stop at the first failure (handy when iterating).
bundle exec rspec --fail-fast

# Reproduce a flaky run with the same random ordering.
bundle exec rspec --seed 12345
```

A green run prints:

```
...............................................................................

Finished in 0.30 seconds (files took 0.4 seconds to load)
79 examples, 0 failures
```

### Sanity check: intentionally fail a test

If you want to confirm the suite is actually exercising your code (and not silently passing because something is wired wrong), introduce a deliberate bug:

1. Open [app/models/user.rb](app/models/user.rb) and change the PIN length rule from `is: 4` to `is: 5`:

   ```ruby
   validates :pin,
             length: { is: 5 },     # was: is: 4
             format: { with: /\A\d{4}\z/, message: "must be 4 digits" },
             if: -> { pin.present? }
   ```

2. Run just the User model spec:

   ```bash
   bundle exec rspec spec/models/user_spec.rb
   ```

3. Expected failure (truncated):

   ```
   Failures:

     1) User validations accepts a valid 4-digit numeric PIN
        Failure/Error: expect(build(:user, pin: "1234")).to be_valid

          expected #<User ...> to be valid, but got errors:
          Pin is the wrong length (should be 5 characters)
        # ./spec/models/user_spec.rb:22

   Finished in 0.04 seconds
   17 examples, 1 failure
   ```

4. **Revert the change** before continuing:

   ```bash
   git checkout app/models/user.rb
   bundle exec rspec spec/models/user_spec.rb    # back to green
   ```

The same approach works for any guarantee in the suite. A few other one-line edits worth trying:

| Break this | …and this spec fails |
| --- | --- |
| Remove `@user.lock!` in [app/services/deposits/create.rb](app/services/deposits/create.rb) | `Deposits::Create … locks the user row to serialize concurrent deposits` |
| Change the error message in `Authentication::Authenticate::GENERIC_ERROR` | `Authentication::Authenticate … uses the same error message for wrong-email and wrong-pin cases` |
| Comment out `add_check_constraint :transactions, "amount_cents > 0"` in the migration and `db:rollback` + re-migrate | `Transaction DB-level guards rejects non-positive amounts via check constraint` |
| Change `expires_in: DEFAULT_EXPIRY` to `1.year` in `JsonWebToken.encode` | `JsonWebToken … adds iat and exp claims automatically` |

If any of those edits don't produce a failure, that's a real bug in the test suite — file it.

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
    "email": "alice@example.com"
  }
}
```

`/login` intentionally returns identity only — no balance. Balance lives at `GET /api/v1/balance` (see next section). This keeps the auth boundary (`/login`) separate from the account-state resource (`/balance`) and avoids stale-cache issues when the client wants the current number after a deposit, withdrawal, or transfer.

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

### 4. Withdraw

```bash
curl -s -X POST "$BASE/withdrawals" \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"amount":"30.00"}'
```

The currency is inferred from your account — no `currency` field is needed.

Response on success:

```json
{
  "balance": { "amount": "970.00", "currency": "USD" },
  "transaction": {
    "id": 2,
    "kind": "withdrawal",
    "amount": { "value": "30.00", "currency": "USD" },
    "balance_after": { "amount": "970.00", "currency": "USD" },
    "created_at": "2026-05-12T22:31:00Z"
  }
}
```

Error responses:

| Status | When |
| --- | --- |
| `401` | Missing/invalid/expired JWT |
| `422 "Insufficient balance"` | `amount > balance_cents` |
| `422 "Amount must be a positive integer"` | Zero/negative amount |
| `422 "Amount must be a numeric value"` | Non-numeric input |
| `422 "amount is required"` | Missing `amount` |
| `500` | DB error mid-transaction |

### 5. Transfer

```bash
curl -s -X POST "$BASE/transfers" \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"to_email":"bob@example.com","amount":"20.00"}'
```

The sender is **always the JWT holder**; this endpoint is push-only (no way to pull funds from another account). Both parties must currently be in the same currency (currency is inferred from the sender's account).

Response on success:

```json
{
  "balance": { "amount": "950.00", "currency": "USD" },
  "transfer": {
    "id": "3f9b1c2d-1234-4abc-9def-0123456789ab",
    "amount": { "value": "20.00", "currency": "USD" },
    "to": { "email": "bob@example.com" },
    "transaction": {
      "id": 3,
      "kind": "transfer_out",
      "balance_after": { "amount": "950.00", "currency": "USD" },
      "created_at": "2026-05-12T22:32:00Z"
    }
  }
}
```

Behind the scenes a `transfer_in` row is written on the recipient's ledger with the **same `transfer_group_id`** — the two rows are linked for audit/dispute flows. Find both legs with:

```sql
SELECT * FROM transactions WHERE transfer_group_id = '<uuid>';
```

Error responses:

| Status | When |
| --- | --- |
| `401` | Missing/invalid/expired JWT |
| `422 "Cannot transfer to that recipient"` | Recipient email not found OR self-transfer (generic to prevent enumeration) |
| `422 "Currency mismatch: account is X, recipient is Y"` | Sender and recipient currencies differ |
| `422 "Insufficient balance"` | Sender doesn't have enough |
| `422 "Amount must be a positive integer"` | Zero/negative amount |
| `422 "Amount must be a numeric value"` | Non-numeric input |
| `422 "to_email and amount are required"` | Missing required fields |
| `500` | DB error mid-transaction |

---

## Architecture overview

```
HTTP --> Api::V1::SessionsController    -> Authentication::Authenticate -> User
                                          \--> JsonWebToken (HS256, 5-min exp)

HTTP --> Api::V1::BalancesController    -> User (via current_user)

HTTP --> Api::V1::DepositsController    -> Deposits::Create    -> txn { user.lock!; +ledger row; +balance }
HTTP --> Api::V1::WithdrawalsController -> Withdrawals::Create -> txn { user.lock!; check balance; -ledger row; -balance }
HTTP --> Api::V1::TransfersController   -> Transfers::Create   -> txn { lock both users by id ASC; 2 ledger rows; both balances }
```

- **Controllers** are skinny. They parse params, call a service object, and render JSON. `MoneyFormatting` concern shares the `format_money`/`money_payload` helpers across all five controllers.
- **Service objects** (`app/services/`) return a small `Result` struct (`success?`, `user`/`sender`, `transaction`, `error`, `status`). Sentinel exceptions (`InsufficientBalance`) are used inside DB transactions for clean rollback on business-rule failures.
- **Models** carry validations + monetize. DB-level check constraints back up the model validations (balance >= 0, amount > 0, currency length = 3).
- **Money** is stored as `*_cents` BIGINT plus a separate `*_currency` ISO 4217 column. Formatting respects each currency's exponent (USD → 2 decimals, JPY → 0).
- **Pessimistic locking** (`user.lock!`) is used inside every money-moving transaction. Transfers lock both users in ascending `id` order to prevent deadlocks under concurrent cross-transfers.
- **Push-only transfers**: the sender is always `current_user` (taken from the JWT). The request body has no `from_email` field, so the API cannot be used to pull / debit another user's account.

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

Each user has a single account currency (USD for Alice/Bob/Charlie/Dave/Erin, INR for Raj/Priya). A deposit must match the account currency, otherwise `422` with `"Currency mismatch: account is USD, deposit was EUR"`. Transfers between accounts of different currencies are rejected with `422 "Currency mismatch: account is USD, recipient is INR"` — no implicit FX conversion in v1. Multi-currency wallets are a clean future extension; the schema already carries currency on every transaction row, so introducing a `Wallet` table later is additive, not a rewrite.

---

## Assumptions

1. **One currency per user.** Mixing currencies in a single account requires an FX layer that's out of scope for a simplified system.
2. **JWT access tokens are short-lived (5 minutes), no refresh endpoint.** The user re-logs in on expiry. For real cross-border traffic you'd add a refresh-token endpoint or longer access tokens.
3. **PINs are 4-digit numeric strings.** Stored as bcrypt hashes via `has_secure_password :pin`. 4-digit PINs are weak against online brute force; in production you'd add rate limiting on `POST /login` (e.g., `rack-attack`).
4. **Withdrawals + transfers are implemented**, but: no overdraft policy (insufficient balance → 422), no transfer fees, no transfer memo field. Cross-currency transfers are rejected (no FX). Recipients are looked up by email; a generic "Cannot transfer to that recipient" error covers both not-found and self-transfer to prevent email enumeration.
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
      withdrawals_controller.rb
      transfers_controller.rb
    application_controller.rb
    concerns/
      money_formatting.rb
  models/
    user.rb
    transaction.rb
  services/
    authentication/
      authenticate.rb
    deposits/
      create.rb
    withdrawals/
      create.rb
    transfers/
      create.rb
    json_web_token.rb
config/
  initializers/money.rb
  routes.rb
db/
  migrate/
    *_create_users.rb
    *_create_transactions.rb
    *_add_transfer_support_to_transactions.rb
  seeds.rb
spec/
  factories/
  models/
  requests/api/v1/
  services/
  support/
```
