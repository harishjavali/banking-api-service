require "rails_helper"

RSpec.describe Deposits::Create do
  let(:user) { create(:user, balance_cents: 100_000, balance_currency: "USD") }

  describe "#call" do
    context "happy path" do
      it "credits the user's balance and records a ledger row" do
        result = described_class.new(user: user, amount_cents: 5_000, currency: "USD").call

        expect(result.success?).to be true
        expect(result.status).to eq(:ok)
        expect(user.reload.balance_cents).to eq(105_000)
        expect(result.transaction).to be_persisted
        expect(result.transaction.balance_after_cents).to eq(105_000)
        expect(result.transaction.kind).to eq("deposit")
        expect(result.transaction.amount_currency).to eq("USD")
      end

      it "is atomic: the ledger row and balance update share one transaction" do
        expect {
          described_class.new(user: user, amount_cents: 5_000, currency: "USD").call
        }.to change { user.reload.balance_cents }.by(5_000)
          .and change(Transaction, :count).by(1)
      end

      it "locks the user row to serialize concurrent deposits" do
        expect_any_instance_of(User).to receive(:lock!).and_call_original

        described_class.new(user: user, amount_cents: 5_000, currency: "USD").call
      end

      it "normalizes lowercase currency input" do
        result = described_class.new(user: user, amount_cents: 5_000, currency: "usd").call

        expect(result.success?).to be true
        expect(result.transaction.amount_currency).to eq("USD")
      end
    end

    context "invalid amount" do
      it "rejects zero amount with 422" do
        result = described_class.new(user: user, amount_cents: 0, currency: "USD").call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
        expect(result.error).to match(/positive/i)
      end

      it "rejects negative amount with 422" do
        result = described_class.new(user: user, amount_cents: -100, currency: "USD").call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
      end

      it "rejects non-integer amount with 422" do
        result = described_class.new(user: user, amount_cents: "100", currency: "USD").call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
      end

      it "does not persist anything on invalid amount" do
        expect {
          described_class.new(user: user, amount_cents: -1, currency: "USD").call
        }.not_to change(Transaction, :count)

        expect(user.reload.balance_cents).to eq(100_000)
      end
    end

    context "currency mismatch" do
      it "rejects a deposit in a different currency with 422" do
        result = described_class.new(user: user, amount_cents: 5_000, currency: "EUR").call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
        expect(result.error).to match(/currency mismatch/i)
      end

      it "does not persist anything on currency mismatch" do
        expect {
          described_class.new(user: user, amount_cents: 5_000, currency: "EUR").call
        }.not_to change(Transaction, :count)

        expect(user.reload.balance_cents).to eq(100_000)
      end
    end

    context "DB failure" do
      it "rolls back the balance and returns 500 when the ledger insert fails" do
        allow(user.transactions).to receive(:create!).and_raise(ActiveRecord::StatementInvalid.new("simulated"))
        allow(user).to receive(:transactions).and_return(user.transactions)

        result = described_class.new(user: user, amount_cents: 5_000, currency: "USD").call

        expect(result.success?).to be false
        expect(result.status).to eq(:internal_server_error)
        expect(user.reload.balance_cents).to eq(100_000)
      end
    end
  end
end
