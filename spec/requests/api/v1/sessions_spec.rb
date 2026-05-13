require "rails_helper"

RSpec.describe "POST /api/v1/login", type: :request do
  let!(:user) { create(:user, email: "alice@example.com", pin: "1234", balance_cents: 100_000) }

  context "with correct credentials" do
    it "returns 200 with a token and user payload" do
      post "/api/v1/login", params: { email: "alice@example.com", pin: "1234" }, as: :json

      expect(response).to have_http_status(:ok)
      expect(json["token"]).to be_a(String).and be_present
      expect(json["user"]).to include(
        "id"      => user.id,
        "email"   => "alice@example.com"
      )
      # Login intentionally does NOT return balance. Balance is a separate
      # resource at GET /api/v1/balance. Locking the exact key set so that
      # re-adding `balance` (or any other field) is a deliberate, test-failing
      # decision rather than a silent contract change.
      expect(json["user"]).not_to have_key("balance")
      expect(json["user"].keys).to contain_exactly("id", "email")
    end

    it "returns a token that decodes back to the user id" do
      post "/api/v1/login", params: { email: "alice@example.com", pin: "1234" }, as: :json

      decoded = JsonWebToken.decode(json["token"])
      expect(decoded[:sub]).to eq(user.id)
    end

    it "treats email case-insensitively" do
      post "/api/v1/login", params: { email: "ALICE@example.com", pin: "1234" }, as: :json

      expect(response).to have_http_status(:ok)
    end
  end

  context "with wrong PIN" do
    it "returns 401 with the generic error" do
      post "/api/v1/login", params: { email: "alice@example.com", pin: "9999" }, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "Invalid email or PIN")
    end
  end

  context "with unknown email" do
    it "returns 401 with the same generic error (no enumeration)" do
      post "/api/v1/login", params: { email: "nobody@example.com", pin: "1234" }, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "Invalid email or PIN")
    end
  end

  context "with missing params" do
    it "returns 401 when email is blank" do
      post "/api/v1/login", params: { pin: "1234" }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 401 when pin is blank" do
      post "/api/v1/login", params: { email: "alice@example.com" }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 401 when body is empty" do
      post "/api/v1/login", params: {}, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
