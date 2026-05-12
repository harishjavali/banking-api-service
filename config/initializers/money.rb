MoneyRails.configure do |config|
  config.default_currency = :usd

  config.locale_backend = :i18n

  config.rounding_mode = BigDecimal::ROUND_HALF_UP

  config.no_cents_if_whole = false

  config.symbol = nil
end
