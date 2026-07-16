class ApplicationController < ActionController::API
  private

  def render_error(status, code)
    render json: { error: code }, status: status
  end
end
