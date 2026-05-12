module Authentication
  class Authenticate
    Result = Struct.new(:success?, :user, :error, :status, keyword_init: true)

    GENERIC_ERROR = "Invalid email or PIN".freeze

    def initialize(email:, pin:)
      @email = email.to_s.downcase.strip
      @pin   = pin.to_s
    end

    def call
      return failure if @email.blank? || @pin.blank?

      user = User.find_by("LOWER(email) = ?", @email)
      return failure unless user
      return failure unless user.authenticate_pin(@pin)

      Result.new(success?: true, user: user, error: nil, status: :ok)
    end

    private

    def failure
      Result.new(success?: false, user: nil, error: GENERIC_ERROR, status: :unauthorized)
    end
  end
end
