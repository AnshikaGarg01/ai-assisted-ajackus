class ApplicationController < ActionController::API
  before_action :authenticate_user!

  private

  def authenticate_user!
    header = request.headers["Authorization"]
    token = header&.split(" ")&.last

    begin
      decoded = JWT.decode(token, Rails.application.secret_key_base, true, algorithm: "HS256")
      @current_user = User.find(decoded[0]["user_id"])
    rescue JWT::DecodeError, ActiveRecord::RecordNotFound
      render json: { error: "Unauthorized" }, status: :unauthorized
    end
  end

  def current_user
    @current_user
  end

  def render_forbidden
    render json: { error: "Forbidden" }, status: :forbidden
  end

  def require_attendee!
    return if current_user.attendee?

    render_forbidden
  end

  def require_organizer_or_admin!
    return if current_user.admin? || current_user.organizer?

    render_forbidden
  end

  def optional_authenticate_user
    header = request.headers["Authorization"]
    token = header&.split(" ")&.last
    return if token.blank?

    begin
      decoded = JWT.decode(token, Rails.application.secret_key_base, true, algorithm: "HS256")
      @current_user = User.find(decoded[0]["user_id"])
    rescue JWT::DecodeError, ActiveRecord::RecordNotFound
      @current_user = nil
    end
  end

  def authorize_event_management!(event = nil)
    event ||= @event
    return if current_user.admin?
    return if event && current_user.organizer? && event.user_id == current_user.id

    render_forbidden
  end

  def authorize_order_access!(order)
    return if current_user.admin?
    return if order.user_id == current_user.id

    render_forbidden
  end

  def orders_scope
    current_user.admin? ? Order.all : current_user.orders
  end
end
