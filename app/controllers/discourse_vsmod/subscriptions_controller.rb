# frozen_string_literal: true

module ::DiscourseVsmod
  class SubscriptionsController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    before_action :ensure_logged_in

    def update
      RateLimiter.new(
        current_user,
        "vsmod-subscription",
        30,
        1.minute
      ).performed!
      project = Project.find_by!(asset_id: params[:asset_id].to_i)
      unless ModUpdates.visible?(project, guardian)
        raise Discourse::InvalidAccess
      end
      level = Integer(params.require(:level).to_s, exception: false)
      raise Discourse::InvalidParameters.new(:level) unless (0..3).cover?(level)
      DistributedMutex.synchronize(
        "vsmod:subscription:#{current_user.id}:#{project.id}"
      ) do
        subscription =
          Subscription.find_by(user_id: current_user.id, project_id: project.id)
        if level.zero?
          subscription&.destroy!
        elsif subscription
          subscription.update!(level: level)
        else
          Subscription.create!(
            user: current_user,
            project: project,
            level: level,
            followed_at: Time.now.utc
          )
        end
      end
      render json: { level: level }
    end
  end
end
