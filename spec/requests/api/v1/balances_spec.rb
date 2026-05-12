require "rails_helper"

RSpec.describe "GET /api/v1/balance", type: :request do
  let(:user) { create(:user, balance_cents: 100_000, balance_currency: "USD") }

  context "with a valid token" do
    it "returns 200 with the balance payload" do
      get "/api/v1/balance", headers: auth_headers_for(user)

      expect(response).to have_http_status(:ok)
      expect(json).to eq(
        "balance" => { "amount" => "1000.00", "currency" => "USD" }
      )
    end
  end

  context "without a token" do
    it "returns 401" do
      get "/api/v1/balance"

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "Unauthorized")
    end

    it "returns 401 when Authorization header is malformed" do
      get "/api/v1/balance", headers: { "Authorization" => "Token abc" }

      expect(response).to have_http_status(:unauthorized)
    end
  end

  context "with an expired token" do
    it "returns 401 with an explanatory error" do
      headers = auth_headers_for(user, expires_in: -1.second)

      get "/api/v1/balance", headers: headers

      expect(response).to have_http_status(:unauthorized)
      expect(json["error"]).to match(/expired/i)
    end
  end

  context "with a tampered token" do
    it "returns 401" do
      headers = auth_headers_for(user)
      headers["Authorization"] = headers["Authorization"] + "tampered"

      get "/api/v1/balance", headers: headers

      expect(response).to have_http_status(:unauthorized)
    end
  end

  context "with a token referencing a deleted user" do
    it "returns 401" do
      headers = auth_headers_for(user)
      user.destroy!

      get "/api/v1/balance", headers: headers

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
