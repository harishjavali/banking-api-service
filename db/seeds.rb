# `balance_cents` stores the SUBUNIT of each currency (money-rails convention),
# not literal US cents. Per ISO 4217: USD subunit = cents (1/100 USD),
# INR subunit = paise (1/100 INR). So `5_000_000` with currency "INR" is
# ₹50,000.00, not ₹50,000,000.
SEED_USERS = [
  { email: "alice@example.com",   pin: "1234", currency: "USD", balance_cents:    100_000 }, # $1,000.00
  { email: "bob@example.com",     pin: "5678", currency: "USD", balance_cents:     50_000 }, # $500.00
  { email: "charlie@example.com", pin: "1111", currency: "USD", balance_cents:     75_000 }, # $750.00 — mid-balance USD user
  { email: "dave@example.com",    pin: "2222", currency: "USD", balance_cents:          0 }, # $0.00 — demo "Insufficient balance"
  { email: "erin@example.com",    pin: "3333", currency: "USD", balance_cents:  1_000_000 }, # $10,000.00 — demo big sender
  { email: "raj@example.com",     pin: "4444", currency: "INR", balance_cents:  5_000_000 }, # ₹50,000.00 — demo "Currency mismatch" from USD senders
  { email: "priya@example.com",   pin: "6666", currency: "INR", balance_cents: 10_000_000 }  # ₹100,000.00 — second INR account for INR→INR transfers
].freeze

SEED_USERS.each do |attrs|
  user = User.find_or_initialize_by(email: attrs[:email])

  if user.new_record?
    user.pin              = attrs[:pin]
    user.balance_cents    = attrs[:balance_cents]
    user.balance_currency = attrs[:currency]
    user.save!

    formatted = Money.new(user.balance_cents, user.balance_currency).format
    puts "Created #{user.email} with starting balance #{formatted}"
  else
    puts "Skipping #{user.email} (already exists; balance untouched)"
  end
end
