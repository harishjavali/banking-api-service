FactoryBot.define do
  factory :transaction do
    user
    kind                { :deposit }
    amount_cents        { 10_000 } # $100.00
    amount_currency     { "USD" }
    balance_after_cents { 110_000 }
  end
end
