# frozen_string_literal: true

module ::DiscourseVsmod
  class DigestMailer < ::UserNotifications
    helper ::UserNotificationsHelper

    def mod_digest(user, rows, kind, date = nil, test_email = nil)
      build_summary_for(user)
      @rows = rows
      @heading = I18n.t("vsmod.mail.#{kind}_heading", date: date)
      @unsubscribe_key =
        UnsubscribeKey.create_key_for(user, "vsmod_#{kind}") unless test_email
      @preferences_url = "#{Discourse.base_url}/my/preferences/emails"
      build_email(
        test_email.presence || user.email,
        subject:
          I18n.t("vsmod.mail.#{kind}_subject", site: @site_name, date: date),
        from_alias: @site_name,
        add_unsubscribe_link: @unsubscribe_key.present?,
        unsubscribe_url:
          (
            if @unsubscribe_key
              "#{Discourse.base_url}/email/unsubscribe/#{@unsubscribe_key}"
            else
              nil
            end
          )
      )
    end
  end
end
