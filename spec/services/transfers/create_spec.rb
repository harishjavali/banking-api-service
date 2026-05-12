require "rails_helper"

RSpec.describe Transfers::Create do
  let!(:sender)    { create(:user, email: "alice@example.com", balance_cents: 100_000, balance_currency: "USD") }
  let!(:recipient) { create(:user, email: "bob@example.com",   balance_cents:  50_000, balance_currency: "USD") }

  describe "#call" do
    context "happy path" do
      it "moves money from sender to recipient and writes two paired ledger rows" do
        result = described_class.new(sender: sender, to_email: recipient.email, amount_cents: 25_000).call

        expect(result.success?).to be true
        expect(result.status).to eq(:ok)
        expect(sender.reload.balance_cents).to eq(75_000)
        expect(recipient.reload.balance_cents).to eq(75_000)
      end

      it "tags both ledger rows with the same transfer_group_id" do
        result = described_class.new(sender: sender, to_email: recipient.email, amount_cents: 10_000).call

        expect(result.sender_transaction.transfer_group_id).to eq(result.transfer_group_id)
        expect(result.recipient_transaction.transfer_group_id).to eq(result.transfer_group_id)
        expect(result.transfer_group_id).to match(
          /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i
        )
      end

      it "writes a transfer_out row on the sender and a transfer_in row on the recipient" do
        described_class.new(sender: sender, to_email: recipient.email, amount_cents: 10_000).call

        out = sender.transactions.transfer_out.first
        inn = recipient.transactions.transfer_in.first

        expect(out).to be_present
        expect(inn).to be_present
        expect(out.amount_cents).to eq(10_000)
        expect(inn.amount_cents).to eq(10_000)
        expect(out.balance_after_cents).to eq(90_000)
        expect(inn.balance_after_cents).to eq(60_000)
        expect(out.transfer_group_id).to eq(inn.transfer_group_id)
      end

      it "is case-insensitive on recipient email" do
        result = described_class.new(sender: sender, to_email: "BOB@example.com", amount_cents: 5_000).call

        expect(result.success?).to be true
      end

      it "trims whitespace on recipient email" do
        result = described_class.new(sender: sender, to_email: "  bob@example.com  ", amount_cents: 5_000).call

        expect(result.success?).to be true
      end

      it "is atomic: sender + recipient balances move together, two rows added" do
        expect {
          described_class.new(sender: sender, to_email: recipient.email, amount_cents: 5_000).call
        }.to change { sender.reload.balance_cents }.by(-5_000)
          .and change { recipient.reload.balance_cents }.by(5_000)
          .and change(Transaction, :count).by(2)
      end
    end

    context "recipient lookup" do
      it "rejects an unknown recipient with the generic error" do
        result = described_class.new(sender: sender, to_email: "ghost@example.com", amount_cents: 1_000).call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
        expect(result.error).to eq(described_class::GENERIC_RECIPIENT_ERROR)
      end

      it "uses the same error for self-transfer (no enumeration)" do
        result = described_class.new(sender: sender, to_email: sender.email, amount_cents: 1_000).call

        expect(result.success?).to be false
        expect(result.error).to eq(described_class::GENERIC_RECIPIENT_ERROR)
      end

      it "rejects self-transfer even when the email casing differs" do
        result = described_class.new(sender: sender, to_email: sender.email.upcase, amount_cents: 1_000).call

        expect(result.success?).to be false
        expect(result.error).to eq(described_class::GENERIC_RECIPIENT_ERROR)
      end

      it "rejects blank to_email" do
        result = described_class.new(sender: sender, to_email: "", amount_cents: 1_000).call

        expect(result.success?).to be false
        expect(result.error).to eq(described_class::GENERIC_RECIPIENT_ERROR)
      end
    end

    context "currency mismatch" do
      let!(:recipient_eur) { create(:user, email: "claire@example.com", balance_cents: 0, balance_currency: "EUR") }

      it "rejects mismatched currencies with 422" do
        result = described_class.new(sender: sender, to_email: recipient_eur.email, amount_cents: 5_000).call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
        expect(result.error).to match(/currency mismatch/i)
      end

      it "does not touch balances on currency mismatch" do
        original_sender    = sender.balance_cents
        original_recipient = recipient_eur.balance_cents
        original_txns      = Transaction.count

        described_class.new(sender: sender, to_email: recipient_eur.email, amount_cents: 5_000).call

        expect(sender.reload.balance_cents).to eq(original_sender)
        expect(recipient_eur.reload.balance_cents).to eq(original_recipient)
        expect(Transaction.count).to eq(original_txns)
      end
    end

    context "insufficient balance" do
      it "rejects with 422 when sender doesn't have enough" do
        result = described_class.new(sender: sender, to_email: recipient.email, amount_cents: 100_001).call

        expect(result.success?).to be false
        expect(result.status).to eq(:unprocessable_content)
        expect(result.error).to eq("Insufficient balance")
      end

      it "leaves both balances and the ledger untouched" do
        original_sender    = sender.balance_cents
        original_recipient = recipient.balance_cents
        original_txns      = Transaction.count

        described_class.new(sender: sender, to_email: recipient.email, amount_cents: 1_000_000).call

        expect(sender.reload.balance_cents).to eq(original_sender)
        expect(recipient.reload.balance_cents).to eq(original_recipient)
        expect(Transaction.count).to eq(original_txns)
      end
    end

    context "invalid amount" do
      it "rejects zero with 422" do
        result = described_class.new(sender: sender, to_email: recipient.email, amount_cents: 0).call

        expect(result.success?).to be false
        expect(result.error).to match(/positive/i)
      end

      it "rejects negative with 422" do
        result = described_class.new(sender: sender, to_email: recipient.email, amount_cents: -10).call

        expect(result.success?).to be false
      end

      it "rejects non-integer with 422" do
        result = described_class.new(sender: sender, to_email: recipient.email, amount_cents: "50").call

        expect(result.success?).to be false
      end
    end

    context "atomicity" do
      it "rolls back the sender debit if the recipient credit insert fails" do
        # Stub at the Transaction layer: only the recipient's leg (kind ==
        # transfer_in) raises. The sender's transfer_out succeeds, then the
        # transaction is rolled back, restoring sender's balance.
        allow_any_instance_of(Transaction).to receive(:save!).and_wrap_original do |orig, *args, **kwargs|
          if orig.receiver.kind == "transfer_in"
            raise ActiveRecord::StatementInvalid.new("simulated")
          end
          orig.call(*args, **kwargs)
        end

        result = described_class.new(sender: sender, to_email: recipient.email, amount_cents: 5_000).call

        expect(result.success?).to be false
        expect(result.status).to eq(:internal_server_error)
        expect(sender.reload.balance_cents).to eq(100_000)
        expect(recipient.reload.balance_cents).to eq(50_000)
        expect(Transaction.count).to eq(0)
      end
    end

    context "concurrency lock ordering" do
      it "acquires the row lock on both users (verifies User.where(...).lock is used)" do
        # ActiveRecord chains: User.where(...).order(:id).lock => SELECT ... FOR UPDATE
        relation = User.where(id: [sender.id, recipient.id]).order(:id)
        allow(User).to receive(:where).and_call_original
        allow(User).to receive(:where).with(id: [sender.id, recipient.id].sort).and_return(relation)
        expect(relation).to receive(:lock).and_call_original

        described_class.new(sender: sender, to_email: recipient.email, amount_cents: 1_000).call
      end
    end
  end
end
