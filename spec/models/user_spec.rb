require "rails_helper"

RSpec.describe User, type: :model do
  describe "associations" do
    it { is_expected.to have_many(:transactions).dependent(:destroy) }
  end

  describe "validations" do
    subject { build(:user) }

    it { is_expected.to validate_presence_of(:email) }
    it { is_expected.to validate_uniqueness_of(:email).case_insensitive }
    it { is_expected.to validate_presence_of(:balance_currency) }
    it { is_expected.to validate_length_of(:balance_currency).is_equal_to(3) }

    it "rejects malformed emails" do
      user = build(:user, email: "not-an-email")
      expect(user).not_to be_valid
      expect(user.errors[:email]).to be_present
    end

    it "accepts a valid 4-digit numeric PIN" do
      expect(build(:user, pin: "1234")).to be_valid
    end

    it "rejects PINs that aren't exactly 4 digits" do
      expect(build(:user, pin: "123")).not_to be_valid
      expect(build(:user, pin: "12345")).not_to be_valid
    end

    it "rejects non-numeric PINs" do
      expect(build(:user, pin: "abcd")).not_to be_valid
      expect(build(:user, pin: "12a4")).not_to be_valid
    end

    it "rejects negative balance_cents" do
      expect(build(:user, balance_cents: -1)).not_to be_valid
    end

    it "rejects non-integer balance_cents" do
      expect(build(:user, balance_cents: 1.5)).not_to be_valid
    end
  end

  describe "#authenticate_pin" do
    let(:user) { create(:user, pin: "5678") }

    it "returns the user when the PIN matches" do
      expect(user.authenticate_pin("5678")).to eq(user)
    end

    it "returns false when the PIN does not match" do
      expect(user.authenticate_pin("0000")).to be false
    end

    it "returns false for blank input" do
      expect(user.authenticate_pin("")).to be false
    end
  end

  describe "email normalization" do
    it "downcases and strips whitespace before validation" do
      user = create(:user, email: "  Alice@Example.COM  ")
      expect(user.email).to eq("alice@example.com")
    end

    it "treats case variants as duplicates" do
      create(:user, email: "alice@example.com")
      duplicate = build(:user, email: "ALICE@EXAMPLE.COM")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:email]).to include("has already been taken")
    end
  end

  describe "money-rails integration" do
    it "#balance returns a Money instance in the user's currency" do
      user = build(:user, balance_cents: 100_000, balance_currency: "USD")
      expect(user.balance).to be_a(Money)
      expect(user.balance.cents).to eq(100_000)
      expect(user.balance.currency.iso_code).to eq("USD")
    end
  end

  describe "DB-level guards" do
    it "rejects a negative balance via the check constraint" do
      user = create(:user)
      expect {
        user.update_column(:balance_cents, -1)
        User.connection.execute("SELECT * FROM users WHERE id = #{user.id}")
        user.reload
      }.to raise_error(ActiveRecord::StatementInvalid, /users_balance_non_negative/)
    end
  end
end
