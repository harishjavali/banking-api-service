require "rails_helper"

RSpec.describe Authentication::Authenticate do
  let!(:user) { create(:user, email: "alice@example.com", pin: "1234") }

  describe "#call" do
    it "returns success with the user for correct credentials" do
      result = described_class.new(email: "alice@example.com", pin: "1234").call

      expect(result.success?).to be true
      expect(result.user).to eq(user)
      expect(result.status).to eq(:ok)
    end

    it "is case-insensitive on email" do
      result = described_class.new(email: "ALICE@example.com", pin: "1234").call

      expect(result.success?).to be true
      expect(result.user).to eq(user)
    end

    it "trims whitespace on email" do
      result = described_class.new(email: "  alice@example.com  ", pin: "1234").call

      expect(result.success?).to be true
    end

    it "returns 401 for wrong PIN" do
      result = described_class.new(email: "alice@example.com", pin: "0000").call

      expect(result.success?).to be false
      expect(result.status).to eq(:unauthorized)
      expect(result.error).to eq(described_class::GENERIC_ERROR)
    end

    it "returns 401 for unknown email (no enumeration leakage)" do
      result = described_class.new(email: "nobody@example.com", pin: "1234").call

      expect(result.success?).to be false
      expect(result.status).to eq(:unauthorized)
      expect(result.error).to eq(described_class::GENERIC_ERROR)
    end

    it "returns 401 for blank email" do
      result = described_class.new(email: "", pin: "1234").call

      expect(result.success?).to be false
      expect(result.status).to eq(:unauthorized)
    end

    it "returns 401 for blank PIN" do
      result = described_class.new(email: "alice@example.com", pin: "").call

      expect(result.success?).to be false
      expect(result.status).to eq(:unauthorized)
    end

    it "uses the same error message for wrong-email and wrong-pin cases" do
      wrong_email = described_class.new(email: "nope@example.com", pin: "1234").call
      wrong_pin   = described_class.new(email: "alice@example.com", pin: "9999").call

      expect(wrong_email.error).to eq(wrong_pin.error)
    end
  end
end
