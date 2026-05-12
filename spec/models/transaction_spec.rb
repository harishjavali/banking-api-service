require "rails_helper"

RSpec.describe Transaction, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:user) }
  end

  describe "validations" do
    subject { build(:transaction) }

    it { is_expected.to validate_numericality_of(:amount_cents).only_integer.is_greater_than(0) }
    it { is_expected.to validate_numericality_of(:balance_after_cents).only_integer.is_greater_than_or_equal_to(0) }
    it { is_expected.to validate_presence_of(:amount_currency) }
    it { is_expected.to validate_length_of(:amount_currency).is_equal_to(3) }

    it "rejects zero or negative amount_cents" do
      expect(build(:transaction, amount_cents: 0)).not_to be_valid
      expect(build(:transaction, amount_cents: -1)).not_to be_valid
    end
  end

  describe "enum :kind" do
    it "defines a :deposit kind backed by integer 0" do
      txn = create(:transaction, kind: :deposit)
      expect(txn.deposit?).to be true
      expect(Transaction.deposit).to include(txn)
    end
  end

  describe "money-rails integration" do
    it "#amount returns a Money instance in the row's currency" do
      txn = build(:transaction, amount_cents: 5_000, amount_currency: "USD")
      expect(txn.amount).to be_a(Money)
      expect(txn.amount.cents).to eq(5_000)
      expect(txn.amount.currency.iso_code).to eq("USD")
    end
  end

  describe "DB-level guards" do
    let(:user) { create(:user) }

    it "rejects non-positive amounts via check constraint" do
      expect {
        described_class.connection.execute(
          "INSERT INTO transactions (user_id, amount_cents, balance_after_cents, amount_currency, kind, created_at, updated_at) " \
          "VALUES (#{user.id}, 0, 0, 'USD', 0, NOW(), NOW())"
        )
      }.to raise_error(ActiveRecord::StatementInvalid, /transactions_amount_positive/)
    end
  end
end
