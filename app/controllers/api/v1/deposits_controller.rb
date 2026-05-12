module Api
  module V1
    class DepositsController < ApplicationController
      include MoneyFormatting

      def create
        currency = params[:currency].to_s.upcase

        if params[:amount].blank? || currency.blank?
          return render_error("amount and currency are required", :unprocessable_content)
        end

        amount_cents = parse_amount_to_cents(params[:amount], currency)
        return if performed?

        result = Deposits::Create.new(
          user:         current_user,
          amount_cents: amount_cents,
          currency:     currency
        ).call

        if result.success?
          render json: success_payload(result), status: :ok
        else
          render_error(result.error, result.status)
        end
      end

      private

      def parse_amount_to_cents(raw_amount, currency)
        # Money::Currency::UnknownCurrency < ArgumentError, so this branch must
        # come BEFORE the ArgumentError catch-all below or we lose the specific
        # "unknown currency" message.
        decimal = BigDecimal(raw_amount.to_s)
        Money.from_amount(decimal, currency).cents
      rescue Money::Currency::UnknownCurrency
        render_error("Unknown currency: #{currency}", :unprocessable_content)
        nil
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
