# frozen_string_literal: true

module ::DiscourseVsmod
  class DigestMailer < ::UserNotifications
    helper ::UserNotificationsHelper

    def mod_digest(user, rows, kind, date = nil, test_email = nil)
      build_summary_for(user)
      @daily = kind == "daily"
      @rows =
        rows.map do |row|
          # Old queued updates contain a combined version list and summary.
          if !@daily && row["release_notes"].blank?
            row.merge(
              "release_notes" => [
                { "label" => row["versions"], "excerpt" => row["summary"] }
              ]
            )
          else
            row
          end
        end
      edition = test_email.present? ? "test" : kind
      @heading = I18n.t("vsmod.mail.#{edition}_heading", date: date)
      @intro =
        if @daily
          I18n.t("vsmod.mail.daily_intro", count: @rows.size)
        else
          I18n.t("vsmod.mail.update_intro")
        end
      @preview = [@intro, *@rows.first(3).pluck("name")].compact_blank
        .join(" · ")
        .truncate(150)
      @unsubscribe_key =
        UnsubscribeKey.create_key_for(user, "vsmod_#{kind}") unless test_email
      @preferences_url = "#{Discourse.base_url}/my/preferences/emails"
      @unsubscribe_url =
        "#{Discourse.base_url}/email/unsubscribe/#{@unsubscribe_key}" if @unsubscribe_key
      build_email(
        test_email.presence || user.email,
        subject:
          I18n.t(
            "vsmod.mail.#{edition}_subject",
            site: @site_name,
            date: date,
            name: @rows.first&.fetch("name", "").to_s.squish.truncate(100)
          ),
        from_alias: @site_name,
        add_unsubscribe_link: @unsubscribe_key.present?,
        unsubscribe_url: @unsubscribe_url
      )
    end
  end
end
