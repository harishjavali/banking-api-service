module Api
  module V1
    class BalancesController < ApplicationController
      include MoneyFormatting

      def show
        render json: {
          balance: money_payload(current_user.balance_cents, current_user.balance_currency)
        }, status: :ok
      end
    end
  end
end
