module Deposits
  class Create
    Result = Struct.new(:success?, :user, :transaction, :error, :status, keyword_init: true)

    def initialize(user:, amount_cents:, currency:)
      @user         = user
      @amount_cents = amount_cents
      @currency     = currency.to_s.upcase
    end

    def call
      return failure("Amount must be a positive integer", :unprocessable_content) unless positive_amount?
      return failure(currency_mismatch_message, :unprocessable_content) unless currency_matches?

      ApplicationRecord.transaction do
        @user.lock!

        new_balance = @user.balance_cents + @amount_cents
        txn = @user.transactions.create!(
          kind: :deposit,
          amount_cents: @amount_cents,
          amount_currency: @currency,
          balance_after_cents: new_balance
        )
        @user.update!(balance_cents: new_balance)

        Result.new(success?: true, user: @user, transaction: txn, error: nil, status: :ok)
      end
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.error("Deposit failed for user=#{@user&.id}: #{e.class}: #{e.message}")
      failure("Internal server error", :internal_server_error)
    end

    private

    def positive_amount?
      @amount_cents.is_a?(Integer) && @amount_cents.positive?
    end

    def currency_matches?
      @currency == @user.balance_currency.to_s.upcase
    end

    def currency_mismatch_message
      "Currency mismatch: account is #{@user.balance_currency}, deposit was #{@currency}"
    end

    def failure(message, status)
      Result.new(success?: false, user: nil, transaction: nil, error: message, status: status)
    end
  end
end
