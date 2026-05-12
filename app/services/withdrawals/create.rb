module Withdrawals
  class Create
    Result = Struct.new(:success?, :user, :transaction, :error, :status, keyword_init: true)

    # Sentinel exception used to roll back the transaction with a specific
    # error code; mirrors the pattern recommended in the Rails guides for
    # business-rule rollback without re-raising as a generic StandardError.
    class InsufficientBalance < StandardError; end

    def initialize(user:, amount_cents:)
      @user         = user
      @amount_cents = amount_cents
    end

    def call
      return failure("Amount must be a positive integer", :unprocessable_content) unless positive_amount?

      txn = nil
      ApplicationRecord.transaction do
        @user.lock!
        raise InsufficientBalance if @amount_cents > @user.balance_cents

        new_balance = @user.balance_cents - @amount_cents
        txn = @user.transactions.create!(
          kind: :withdrawal,
          amount_cents: @amount_cents,
          amount_currency: @user.balance_currency,
          balance_after_cents: new_balance
        )
        @user.update!(balance_cents: new_balance)
      end

      Result.new(success?: true, user: @user, transaction: txn, error: nil, status: :ok)
    rescue InsufficientBalance
      failure("Insufficient balance", :unprocessable_content)
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.error("Withdrawal failed for user=#{@user&.id}: #{e.class}: #{e.message}")
      failure("Internal server error", :internal_server_error)
    end

    private

    def positive_amount?
      @amount_cents.is_a?(Integer) && @amount_cents.positive?
    end

    def failure(message, status)
      Result.new(success?: false, user: nil, transaction: nil, error: message, status: status)
    end
  end
end
