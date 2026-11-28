# frozen_string_literal: true

module ::DiscourseVsmod
  class EmailUnsubscriber < ::EmailControllerHelper::BaseEmailUnsubscriber
    def unsubscribe(params)
      # One-click applies to this plugin's email subscription only.
      super(params) unless params["List-Unsubscribe"] == "One-Click"
      if unsubscribe_key.unsubscribe_key_type == "vsmod_daily"
        key_owner.user_option.update!(vsmod_daily_email: false)
      else
        Subscription.where(user_id: key_owner.id, level: 3).update_all(
          level: 2,
          updated_at: Time.now.utc
        )
      end
      true
    end
  end
end
