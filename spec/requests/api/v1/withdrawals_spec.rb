require "rails_helper"

RSpec.describe "POST /api/v1/withdrawals", type: :request do
  let(:user) { create(:user, balance_cents: 100_000, balance_currency: "USD") }

  context "happy path" do
    it "debits the balance and returns the new balance + transaction" do
      post "/api/v1/withdrawals",
           params: { amount: "25.00" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:ok)
      expect(json["balance"]).to eq("amount" => "975.00", "currency" => "USD")
      expect(json["transaction"]).to include("kind" => "withdrawal")
      expect(json["transaction"]["amount"]).to eq("value" => "25.00", "currency" => "USD")
      expect(json["transaction"]["balance_after"]).to eq("amount" => "975.00", "currency" => "USD")

      expect(user.reload.balance_cents).to eq(97_500)
      expect(user.transactions.withdrawal.count).to eq(1)
    end

    it "handles small fractional amounts correctly" do
      post "/api/v1/withdrawals",
           params: { amount: "0.01" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:ok)
      expect(user.reload.balance_cents).to eq(99_999)
    end
  end

  context "insufficient balance" do
    it "returns 422 and does not change the balance" do
      post "/api/v1/withdrawals",
           params: { amount: "10000.00" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to eq("Insufficient balance")
      expect(user.reload.balance_cents).to eq(100_000)
    end
  end

  context "invalid amount" do
    it "rejects zero with 422" do
      post "/api/v1/withdrawals",
           params: { amount: "0.00" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to match(/positive/i)
    end

    it "rejects negative with 422" do
      post "/api/v1/withdrawals",
           params: { amount: "-10.00" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects non-numeric with 422" do
      post "/api/v1/withdrawals",
           params: { amount: "abc" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to match(/numeric/i)
    end

    it "rejects missing amount with 422" do
      post "/api/v1/withdrawals",
           params: {},
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  context "auth failures" do
    it "returns 401 without a token" do
      post "/api/v1/withdrawals", params: { amount: "10.00" }, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(user.reload.balance_cents).to eq(100_000)
    end

    it "returns 401 with an expired token" do
      post "/api/v1/withdrawals",
           params: { amount: "10.00" },
           headers: auth_headers_for(user, expires_in: -1.second),
           as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
