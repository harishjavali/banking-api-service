class Transaction < ApplicationRecord
  belongs_to :user

  enum :kind, {
    deposit:      0,
    withdrawal:   1,
    transfer_out: 2,
    transfer_in:  3
  }

  monetize :amount_cents, with_model_currency: :amount_currency, allow_nil: false

  validates :amount_cents,
            numericality: { only_integer: true, greater_than: 0 }

  validates :balance_after_cents,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  validates :amount_currency,
            presence: true,
            length: { is: 3 }
end
