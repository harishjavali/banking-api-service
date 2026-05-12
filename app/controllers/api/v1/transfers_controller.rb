module Api
  module V1
    class TransfersController < ApplicationController
      include MoneyFormatting

      def create
        if params[:to_email].blank? || params[:amount].blank?
          return render_error("to_email and amount are required", :unprocessable_content)
        end

        amount_cents = parse_amount_to_cents(params[:amount], current_user.balance_currency)
        return if performed?

        # Sender = the JWT holder, ALWAYS. The request body has no `from_email`
        # or equivalent; this endpoint is push-only.
        result = Transfers::Create.new(
          sender:       current_user,
          to_email:     params[:to_email],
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
        sender_txn = result.sender_transaction

        {
          balance: money_payload(result.sender.balance_cents, result.sender.balance_currency),
          transfer: {
            id: result.transfer_group_id,
            amount: {
              value:    format_money(sender_txn.amount_cents, sender_txn.amount_currency),
              currency: sender_txn.amount_currency
            },
            to: { email: result.recipient.email },
            transaction: {
              id:   sender_txn.id,
              kind: sender_txn.kind,
              balance_after: money_payload(sender_txn.balance_after_cents, sender_txn.amount_currency),
              created_at:    sender_txn.created_at.iso8601
            }
          }
        }
      end
    end
  end
end
