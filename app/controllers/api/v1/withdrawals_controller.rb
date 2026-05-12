module Api
  module V1
    class WithdrawalsController < ApplicationController
      include MoneyFormatting

      def create
        return render_error("amount is required", :unprocessable_content) if params[:amount].blank?

        amount_cents = parse_amount_to_cents(params[:amount], current_user.balance_currency)
        return if performed?

        # Sender = the JWT holder. There is no parameter that lets a caller
        # withdraw from a different account.
        result = Withdrawals::Create.new(
          user:         current_user,
          amount_cents: amount_cents
        ).call

        if result.success?
          render json: success_payload(result), status: :ok
        else
          render_error(result.error, result.status)
        end
      end

      private

      def parse_amount_to_cents(raw_amount, currency)
        decimal = BigDecimal(raw_amount.to_s)
        Money.from_amount(decimal, currency).cents
      rescue ArgumentError, TypeError
        render_error("Amount must be a numeric value", :unprocessable_content)
        nil
      end

      def success_payload(result)
        txn = result.transaction
        {
          balance: money_payload(result.user.balance_cents, result.user.balance_currency),
          transaction: {
            id:   txn.id,
            kind: txn.kind,
            amount: {
              value:    format_money(txn.amount_cents, txn.amount_currency),
              currency: txn.amount_currency
            },
            balance_after: money_payload(txn.balance_after_cents, txn.amount_currency),
            created_at: txn.created_at.iso8601
          }
        }
      end
    end
  end
end
