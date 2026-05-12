module Api
  module V1
    class SessionsController < ApplicationController
      skip_before_action :authenticate_user!, only: :create

      def create
        result = Authentication::Authenticate.new(
          email: params[:email],
          pin:   params[:pin]
        ).call

        if result.success?
          token = JsonWebToken.encode({ sub: result.user.id })
          render json: {
            token: token,
            user:  user_payload(result.user)
          }, status: :ok
        else
          render_error(result.error, result.status)
        end
      end

      private

      def user_payload(user)
        {
          id:    user.id,
          email: user.email,
          balance: {
            amount:   format_money(user.balance_cents, user.balance_currency),
            currency: user.balance_currency
          }
        }
      end

      def format_money(cents, currency)
        money = Money.new(cents, currency)
        sprintf("%.#{money.currency.exponent}f", money.to_d)
      end
    end
  end
end
