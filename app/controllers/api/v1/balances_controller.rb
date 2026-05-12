module Api
  module V1
    class BalancesController < ApplicationController
      def show
        render json: {
          balance: {
            amount:   format_money(current_user.balance_cents, current_user.balance_currency),
            currency: current_user.balance_currency
          }
        }, status: :ok
      end

      private

      def format_money(cents, currency)
        money = Money.new(cents, currency)
        sprintf("%.#{money.currency.exponent}f", money.to_d)
      end
    end
  end
end
