class ApplicationController < ActionController::API
  before_action :authenticate_user!

  rescue_from ActiveRecord::RecordNotFound,        with: :render_not_found
  rescue_from ActionController::ParameterMissing,  with: :render_bad_request
  rescue_from JWT::DecodeError,                    with: :render_unauthorized
  rescue_from JWT::ExpiredSignature,               with: :render_unauthorized

  attr_reader :current_user

  private

  def authenticate_user!
    token = bearer_token
    return render_unauthorized if token.blank?

    payload = JsonWebToken.decode(token)
    @current_user = User.find(payload[:sub])
  rescue JWT::ExpiredSignature
    render_unauthorized("Token has expired")
  rescue JWT::DecodeError, ActiveRecord::RecordNotFound
    render_unauthorized
  end

  def bearer_token
    header = request.headers["Authorization"].to_s
    return nil unless header.start_with?("Bearer ")

    header.split(" ", 2).last
  end

  def render_error(message, status)
    render json: { error: message }, status: status
  end

  def render_unauthorized(message = "Unauthorized")
    render_error(message, :unauthorized)
  end

  def render_not_found(_e = nil)
    render_error("Resource not found", :not_found)
  end

  def render_bad_request(e)
    render_error(e.message, :bad_request)
  end
end
