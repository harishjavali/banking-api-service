require "rails_helper"

RSpec.describe Withdrawals::Create do
  let(:user) { create(:user, balance_cents: 100_000, balance_currency: "USD") }

  describe "#call" do
    context "happy path" do
      it "debits the user's balance and writes a withdrawal ledger row" do
        result = described_class.new(user: user, amount_cents: 5_000).call

        expect(result.success?).to be true
        expect(result.status).to eq(:ok)
        expect(user.reload.balance_cents).to eq(95_000)
        expect(result.transaction).to be_persisted
        expect(result.transaction.kind).to eq("withdrawal")
        expect(result.transaction.amount_cents).to eq(5_000)
        expect(result.transaction.balance_after_cents).to eq(95_000)
        expect(result.transaction.amount_currency).to eq("USD")
      end

      it "is atomic: balance change and ledger row commit together" do
        expect {
          described_class.new(user: user, amount_cents: 5_000).call
        }.to change { user.reload.balance_cents }.by(-5_000)
          .and change(Transaction.where(kind: :withdrawal), :count).by(1)
      end

      it "locks the user row before checking balance" do
        expect_any_instance_of(User).to receive(:lock!).and_call_original

        described_class.new(user: user, amount_cents: 5_000).call
      end

      it "allows withdrawing the full balance (boundary)" do
        result = described_class.new(user: user, amount_cents: 100_000).call

        expect(result.success?).to be true
        expect(user.reload.balance_cents).to eq(0)
      end
    end

    context "insufficient balance" do
      it "returns 422 with the InsufficientBalance message" do
        result = described_class.new(user: user, amount_cents: 100_001).call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
        expect(result.error).to eq("Insufficient balance")
      end

      it "leaves the balance untouched and writes no ledger row" do
        expect {
          described_class.new(user: user, amount_cents: 1_000_000).call
        }.not_to change(Transaction, :count)

        expect(user.reload.balance_cents).to eq(100_000)
      end

      it "rolls back the row-level lock so a subsequent valid withdrawal still works" do
        # First call should fail; second call (within budget) should succeed.
        described_class.new(user: user, amount_cents: 1_000_000).call
        result = described_class.new(user: user, amount_cents: 50_000).call

        expect(result.success?).to be true
        expect(user.reload.balance_cents).to eq(50_000)
      end
    end

    context "invalid amount" do
      it "rejects zero with 422" do
        result = described_class.new(user: user, amount_cents: 0).call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
        expect(result.error).to match(/positive/i)
      end

      it "rejects negative with 422" do
        result = described_class.new(user: user, amount_cents: -10).call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
      end

      it "rejects non-integer with 422" do
        result = described_class.new(user: user, amount_cents: "50").call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
      end
    end

    context "DB failure" do
      it "returns 500 and rolls back the balance change" do
        allow_any_instance_of(User).to receive(:transactions).and_wrap_original do |orig, *args|
          rel = orig.call(*args)
          allow(rel).to receive(:create!).and_raise(ActiveRecord::StatementInvalid.new("simulated"))
          rel
        end

        result = described_class.new(user: user, amount_cents: 5_000).call

        expect(result.success?).to be false
        expect(result.status).to eq(:internal_server_error)
        expect(user.reload.balance_cents).to eq(100_000)
      end
    end
  end
end
