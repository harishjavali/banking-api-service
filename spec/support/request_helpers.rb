module RequestHelpers
  def auth_headers_for(user, expires_in: JsonWebToken::DEFAULT_EXPIRY)
    token = JsonWebToken.encode({ sub: user.id }, expires_in: expires_in)
    { "Authorization" => "Bearer #{token}" }
  end

  def json
    JSON.parse(response.body)
  end
end

RSpec.configure do |config|
  config.include RequestHelpers, type: :request
end
