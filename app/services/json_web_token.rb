class JsonWebToken
  ALGORITHM      = "HS256".freeze
  DEFAULT_EXPIRY = 5.minutes

  class << self
    def encode(payload, expires_in: DEFAULT_EXPIRY)
      claims = payload.dup
      now    = Time.current
      claims[:iat] = now.to_i
      claims[:exp] = (now + expires_in).to_i

      JWT.encode(claims, secret, ALGORITHM)
    end

    def decode(token)
      decoded, _header = JWT.decode(token, secret, true, algorithm: ALGORITHM)
      HashWithIndifferentAccess.new(decoded)
    end

    private

    def secret
      Rails.application.credentials.jwt_secret.presence ||
        Rails.application.secret_key_base
    end
  end
end
