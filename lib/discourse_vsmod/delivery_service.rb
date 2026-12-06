# frozen_string_literal: true

module ::DiscourseVsmod
  class DeliveryService
    def self.deliver(id)
      DistributedMutex.synchronize(
        "vsmod:delivery:#{id}",
        validity: 30.minutes
      ) do
        delivery = Delivery.find_by(id: id)
        return if !delivery || delivery.completed_at
        user = delivery.user
        if delivery.created_at < 3.days.ago
          return delivery.update!(completed_at: Time.now.utc)
        end
        unless SiteSetting.vsmod_enabled && user && user.active? &&
                 !user.suspended?
          return delivery.update!(completed_at: Time.now.utc)
        end
        if delivery.payload["kind"] == "daily"
          deliver_daily(delivery, user)
        else
          deliver_update(delivery, user)
        end
      end
    end

    def self.deliver_daily(delivery, user)
      unless SiteSetting.vsmod_daily_email_enabled &&
               !SiteSetting.disable_digest_emails? &&
               user.user_option.vsmod_daily_email && EmailPolicy.allowed?(user)
        return delivery.update!(completed_at: Time.now.utc)
      end
      # Retries expire after three days so stale mail cannot accumulate indefinitely.
      date = Date.iso8601(delivery.payload.fetch("date"))
      if date < DailyDigest.zone.today - 3
        return delivery.update!(completed_at: Time.now.utc)
      end
      rows =
        DailyDigest.visible_rows(DailyDigest.entries_for(date), user.guardian)
      return delivery.update!(completed_at: Time.now.utc) if rows.empty?
      send_email(delivery, user, rows, "daily", date.iso8601) do |translated|
        unless SiteSetting.vsmod_daily_email_enabled &&
                 !SiteSetting.disable_digest_emails? &&
                 user.user_option.vsmod_daily_email
          next []
        end
        visible =
          DailyDigest.visible_rows(
            DailyDigest.entries_for(date),
            user.guardian
          ).pluck("assetid")
        translated.select { |row| visible.include?(row["assetid"]) }
      end
    end

    def self.deliver_update(delivery, user)
      project = delivery.project
      subscription =
        Subscription.find_by(project_id: project&.id, user_id: user.id)
      unless subscription && subscription.level >= 2 &&
               subscription.followed_at <= delivery.created_at &&
               ModUpdates.visible?(project, user.guardian)
        return delivery.update!(completed_at: Time.now.utc)
      end
      if !delivery.notification_sent_at
        Delivery.transaction do
          Notification.create!(
            user_id: user.id,
            topic_id: project.topic_id,
            post_number: 1,
            notification_type: Notification.types[:custom],
            data: {
              message: "vsmod_update",
              title: "vsmod.updated",
              topic_title: project.snapshot["name"].to_s.truncate(200)
            }.to_json,
            skip_send_email: true
          )
          delivery.update!(notification_sent_at: Time.now.utc)
        end
      end
      unless subscription.level == 3 && delivery.payload["email"] &&
               EmailPolicy.allowed?(user)
        return delivery.update!(completed_at: Time.now.utc)
      end
      row =
        delivery
          .payload
          .slice(
            "name",
            "summary",
            "author",
            "tags",
            "versions",
            "release_notes"
          )
          .merge("url" => project.topic.url)
      send_email(delivery, user, [row], "update", nil) do |translated|
        still_following = Subscription.exists?(id: subscription.id, level: 3)
        if still_following && ModUpdates.visible?(project.reload, user.guardian)
          translated
        else
          []
        end
      end
    end

    def self.send_email(delivery, user, rows, kind, date)
      locale = AiMetadata.locale_for(user)
      rows = rows.map { |row| AiMetadata.prepare(row, locale) }
      # Translation may take several requests. Recheck consent and visibility before SMTP.
      rows = EmailPolicy.allowed?(user.reload) ? yield(rows) : []
      return delivery.update!(completed_at: Time.now.utc) if rows.empty?
      I18n.with_locale(locale) do
        message = DigestMailer.mod_digest(user, rows, kind, date)
        result = Email::Sender.new(message, "vsmod_#{kind}", user).send
        unless result.is_a?(EmailLog) && result.persisted?
          raise AiMetadata::Unavailable, I18n.t("vsmod.email_failed")
        end
      end
      delivery.update!(email_sent_at: Time.now.utc, completed_at: Time.now.utc)
    end
  end
end
