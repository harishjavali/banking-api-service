FactoryBot.define do
  factory :user do
    sequence(:email) { |n| "user#{n}@example.com" }
    pin              { "1234" }
    balance_cents    { 100_000 } # $1,000.00 default
    balance_currency { "USD" }

    trait :alice do
      email            { "alice@example.com" }
      pin              { "1234" }
      balance_cents    { 100_000 } # $1,000.00
      balance_currency { "USD" }
    end

    trait :bob do
      email            { "bob@example.com" }
      pin              { "5678" }
      balance_cents    { 50_000 } # $500.00
      balance_currency { "USD" }
    end
  end
end
