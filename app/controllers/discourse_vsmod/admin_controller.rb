# frozen_string_literal: true

module ::DiscourseVsmod
  class AdminController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    before_action :ensure_logged_in
    before_action :ensure_admin

    def test_email
      RateLimiter.new(
        current_user,
        "vsmod-test-email",
        3,
        10.minutes
      ).performed!
      email = params.require(:email).to_s.strip
      unless Email.is_valid?(email)
        raise Discourse::InvalidParameters.new(:email)
      end
      if I18n.available_locales.map(&:to_s).exclude?(params[:locale].to_s)
        raise Discourse::InvalidParameters.new(:locale)
      end
      unless AiMetadata.enabled?
        return(
          render json: {
                   errors: [I18n.t("vsmod.ai_required")]
                 },
                 status: :unprocessable_entity
        )
      end
      token = SecureRandom.hex(16)
      Discourse.cache.write(
        "vsmod:test:#{current_user.id}:#{token}",
        "queued",
        expires_in: 30.minutes
      )
      Jobs.enqueue(
        :vsmod_test_email,
        user_id: current_user.id,
        email: email,
        locale: params[:locale],
        token: token
      )
      render json: { token: token }
    end

    def test_status
      status =
        Discourse.cache.read("vsmod:test:#{current_user.id}:#{params[:token]}")
      render json: status.is_a?(Hash) ? status : { status: status || "failed" }
    end
  end
end
