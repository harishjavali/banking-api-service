SEED_USERS = [
  { email: "alice@example.com", pin: "1234", balance_cents: 100_000 }, # $1,000.00
  { email: "bob@example.com",   pin: "5678", balance_cents:  50_000 }  # $500.00
].freeze

SEED_USERS.each do |attrs|
  user = User.find_or_initialize_by(email: attrs[:email])

  if user.new_record?
    user.pin              = attrs[:pin]
    user.balance_cents    = attrs[:balance_cents]
    user.balance_currency = "USD"
    user.save!

    formatted = Money.new(user.balance_cents, user.balance_currency).format
    puts "Created #{user.email} with starting balance #{formatted}"
  else
    puts "Skipping #{user.email} (already exists; balance untouched)"
  end
end
