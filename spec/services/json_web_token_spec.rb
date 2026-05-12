require "rails_helper"

RSpec.describe JsonWebToken do
  describe ".encode and .decode" do
    it "round-trips a payload" do
      token = described_class.encode({ sub: 42 })
      decoded = described_class.decode(token)

      expect(decoded[:sub]).to eq(42)
    end

    it "adds iat and exp claims automatically" do
      freeze_time = Time.zone.local(2026, 5, 12, 12, 0, 0)
      travel_to(freeze_time) do
        token   = described_class.encode({ sub: 1 })
        decoded = described_class.decode(token)

        expect(decoded[:iat]).to eq(freeze_time.to_i)
        expect(decoded[:exp]).to eq((freeze_time + JsonWebToken::DEFAULT_EXPIRY).to_i)
      end
    end

    it "supports a custom expires_in" do
      freeze_time = Time.zone.local(2026, 5, 12, 12, 0, 0)
      travel_to(freeze_time) do
        token   = described_class.encode({ sub: 1 }, expires_in: 1.hour)
        decoded = described_class.decode(token)

        expect(decoded[:exp]).to eq((freeze_time + 1.hour).to_i)
      end
    end
  end

  describe ".decode error handling" do
    it "raises JWT::ExpiredSignature on an expired token" do
      token = described_class.encode({ sub: 1 }, expires_in: -1.second)

      expect { described_class.decode(token) }.to raise_error(JWT::ExpiredSignature)
    end

    it "raises JWT::DecodeError on a tampered token" do
      token  = described_class.encode({ sub: 1 })
      tampered = token + "x"

      expect { described_class.decode(tampered) }
        .to raise_error(JWT::DecodeError)
    end
  end

  describe "secret resolution" do
    it "falls back to secret_key_base when credentials.jwt_secret is unset" do
      allow(Rails.application.credentials).to receive(:jwt_secret).and_return(nil)

      expect { described_class.encode({ sub: 1 }) }.not_to raise_error
    end
  end
end
