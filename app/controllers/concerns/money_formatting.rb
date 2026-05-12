module MoneyFormatting
  extend ActiveSupport::Concern

  private

  # Format an integer minor-unit amount as a decimal string with the right
  # number of fraction digits for the given ISO 4217 currency.
  # USD/EUR/GBP -> 2 decimals, JPY -> 0, BHD -> 3, etc.
  def format_money(cents, currency)
    money = Money.new(cents, currency)
    sprintf("%.#{money.currency.exponent}f", money.to_d)
  end

  def money_payload(cents, currency)
    { amount: format_money(cents, currency), currency: currency }
  end
end
