require "rails_helper"

RSpec.describe "POST /api/v1/deposits", type: :request do
  let(:user) { create(:user, balance_cents: 100_000, balance_currency: "USD") }

  context "happy path" do
    it "credits the balance and returns the transaction" do
      post "/api/v1/deposits",
           params: { amount: "50.00", currency: "USD" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:ok)
      expect(json["balance"]).to eq("amount" => "1050.00", "currency" => "USD")
      expect(json["transaction"]).to include(
        "kind" => "deposit"
      )
      expect(json["transaction"]["amount"]).to eq("value" => "50.00", "currency" => "USD")
      expect(json["transaction"]["balance_after"]).to eq("amount" => "1050.00", "currency" => "USD")

      expect(user.reload.balance_cents).to eq(105_000)
      expect(user.transactions.count).to eq(1)
    end

    it "handles small fractional amounts correctly" do
      post "/api/v1/deposits",
           params: { amount: "0.01", currency: "USD" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:ok)
      expect(user.reload.balance_cents).to eq(100_001)
    end

    it "calls lock! on the user row" do
      expect_any_instance_of(User).to receive(:lock!).and_call_original

      post "/api/v1/deposits",
           params: { amount: "50.00", currency: "USD" },
           headers: auth_headers_for(user),
           as: :json
    end
  end

  context "invalid amounts" do
    it "rejects zero with 422" do
      post "/api/v1/deposits",
           params: { amount: "0.00", currency: "USD" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to match(/positive/i)
      expect(user.reload.balance_cents).to eq(100_000)
    end

    it "rejects negative with 422" do
      post "/api/v1/deposits",
           params: { amount: "-50.00", currency: "USD" },
           headers: auth_headers_for(user),
           as: :json

      expect(response.status).to be_between(422, 422)
      expect(user.reload.balance_cents).to eq(100_000)
    end

    it "rejects non-numeric with 422" do
      post "/api/v1/deposits",
           params: { amount: "fifty", currency: "USD" },
           headers: auth_headers_for(user),
           as: :json

      expect(response.status).to eq(422)
      expect(json["error"]).to match(/numeric/i)
    end

    it "rejects missing amount with 422" do
      post "/api/v1/deposits",
           params: { currency: "USD" },
           headers: auth_headers_for(user),
           as: :json

      expect(response.status).to eq(422)
    end

    it "rejects missing currency with 422" do
      post "/api/v1/deposits",
           params: { amount: "10.00" },
           headers: auth_headers_for(user),
           as: :json

      expect(response.status).to eq(422)
    end
  end

  context "currency mismatch" do
    it "rejects mismatched currency with 422" do
      post "/api/v1/deposits",
           params: { amount: "50.00", currency: "EUR" },
           headers: auth_headers_for(user),
           as: :json

      expect(response.status).to eq(422)
      expect(json["error"]).to match(/currency mismatch/i)
      expect(user.reload.balance_cents).to eq(100_000)
    end

    it "rejects unknown currency code with 422" do
      post "/api/v1/deposits",
           params: { amount: "50.00", currency: "ZZZ" },
           headers: auth_headers_for(user),
           as: :json

      expect(response.status).to eq(422)
      expect(json["error"]).to match(/unknown currency/i)
    end
  end

  context "auth failures" do
    it "returns 401 without a token" do
      post "/api/v1/deposits",
           params: { amount: "50.00", currency: "USD" },
           as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(user.reload.balance_cents).to eq(100_000)
    end

    it "returns 401 with an expired token" do
      post "/api/v1/deposits",
           params: { amount: "50.00", currency: "USD" },
           headers: auth_headers_for(user, expires_in: -1.second),
           as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  context "transactional integrity" do
    it "rolls back the balance if the ledger insert fails mid-flight" do
      allow_any_instance_of(User).to receive(:transactions).and_wrap_original do |orig, *args|
        rel = orig.call(*args)
        allow(rel).to receive(:create!).and_raise(ActiveRecord::StatementInvalid.new("simulated"))
        rel
      end

      post "/api/v1/deposits",
           params: { amount: "50.00", currency: "USD" },
           headers: auth_headers_for(user),
           as: :json

      expect(response).to have_http_status(:internal_server_error)
      expect(user.reload.balance_cents).to eq(100_000)
      expect(Transaction.count).to eq(0)
    end
  end
end
