class User < ApplicationRecord
  has_secure_password :pin

  has_many :transactions, dependent: :destroy

  monetize :balance_cents, with_model_currency: :balance_currency, allow_nil: false

  before_validation :normalize_email

  validates :email,
            presence: true,
            uniqueness: { case_sensitive: false },
            format: { with: URI::MailTo::EMAIL_REGEXP }

  validates :pin,
            length: { is: 4 },
            format: { with: /\A\d{4}\z/, message: "must be 4 digits" },
            if: -> { pin.present? }

  validates :balance_cents,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  validates :balance_currency,
            presence: true,
            length: { is: 3 }

  private

  def normalize_email
    return if email.blank?
    self.email = email.to_s.downcase.strip
  end
end
