require "rails_helper"

RSpec.describe "POST /api/v1/transfers", type: :request do
  let(:sender)    { create(:user, email: "alice@example.com", balance_cents: 100_000, balance_currency: "USD") }
  let!(:recipient) { create(:user, email: "bob@example.com",  balance_cents:  50_000, balance_currency: "USD") }

  context "happy path" do
    it "transfers money and returns the new balance + transfer envelope" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "20.00" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:ok)
      expect(json["balance"]).to eq("amount" => "980.00", "currency" => "USD")
      expect(json["transfer"]).to include(
        "id" => kind_of(String)
      )
      expect(json["transfer"]["amount"]).to eq("value" => "20.00", "currency" => "USD")
      expect(json["transfer"]["to"]).to eq("email" => "bob@example.com")
      expect(json["transfer"]["transaction"]).to include("kind" => "transfer_out")
      expect(json["transfer"]["transaction"]["balance_after"]).to eq("amount" => "980.00", "currency" => "USD")

      expect(sender.reload.balance_cents).to eq(98_000)
      expect(recipient.reload.balance_cents).to eq(52_000)
    end

    it "creates exactly two ledger rows linked by the same transfer_group_id" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "10.00" },
           headers: auth_headers_for(sender),
           as: :json

      uuid = json["transfer"]["id"]
      rows = Transaction.where(transfer_group_id: uuid)

      expect(rows.count).to eq(2)
      expect(rows.map(&:kind)).to match_array(%w[transfer_out transfer_in])
    end
  end

  context "recipient rejection" do
    it "returns the generic error for an unknown recipient" do
      post "/api/v1/transfers",
           params: { to_email: "ghost@example.com", amount: "10.00" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to eq("Cannot transfer to that recipient")
      expect(sender.reload.balance_cents).to eq(100_000)
    end

    it "returns the same generic error for self-transfer (no enumeration)" do
      post "/api/v1/transfers",
           params: { to_email: sender.email, amount: "10.00" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to eq("Cannot transfer to that recipient")
      expect(sender.reload.balance_cents).to eq(100_000)
    end
  end

  context "currency mismatch" do
    let!(:eur_user) { create(:user, email: "claire@example.com", balance_cents: 0, balance_currency: "EUR") }

    it "rejects with 422 and an explicit message" do
      post "/api/v1/transfers",
           params: { to_email: eur_user.email, amount: "10.00" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to match(/currency mismatch/i)
      expect(sender.reload.balance_cents).to eq(100_000)
    end
  end

  context "insufficient balance" do
    it "rejects with 422" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "5000.00" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to eq("Insufficient balance")
      expect(sender.reload.balance_cents).to eq(100_000)
      expect(recipient.reload.balance_cents).to eq(50_000)
    end
  end

  context "invalid input" do
    it "rejects zero amount with 422" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "0.00" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to match(/positive/i)
    end

    it "rejects negative amount with 422" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "-10.00" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects non-numeric amount with 422" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "ten" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["error"]).to match(/numeric/i)
    end

    it "rejects missing to_email with 422" do
      post "/api/v1/transfers",
           params: { amount: "10.00" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects missing amount with 422" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  context "security: cannot pull money" do
    it "ignores any from_email-like params; sender is always the JWT holder" do
      # Even if the caller tries to specify a different sender, current_user
      # is taken from the JWT.
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "10.00", from_email: "bob@example.com" },
           headers: auth_headers_for(sender),
           as: :json

      expect(response).to have_http_status(:ok)
      # The sender debited is alice (the JWT holder), not bob.
      expect(sender.reload.balance_cents).to eq(99_000)
      expect(recipient.reload.balance_cents).to eq(51_000)
    end
  end

  context "auth failures" do
    it "returns 401 without a token" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "10.00" },
           as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(sender.reload.balance_cents).to eq(100_000)
      expect(recipient.reload.balance_cents).to eq(50_000)
    end

    it "returns 401 with an expired token" do
      post "/api/v1/transfers",
           params: { to_email: recipient.email, amount: "10.00" },
           headers: auth_headers_for(sender, expires_in: -1.second),
           as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
