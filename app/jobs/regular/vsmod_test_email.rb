# frozen_string_literal: true

module ::Jobs
  class VsmodTestEmail < ::Jobs::Base
    sidekiq_options queue: "low", retry: false

    def execute(args)
      status_key = "vsmod:test:#{args[:user_id]}:#{args[:token]}"
      stage = "eligibility"
      user = User.find_by(id: args[:user_id])
      unless user&.admin? &&
               ::DiscourseVsmod::EmailPolicy.allowed?(user, test: true)
        raise ::DiscourseVsmod::AiMetadata::Unavailable,
              I18n.t("vsmod.email_failed")
      end
      day = ::DiscourseVsmod::DailyDigest.zone.today - 1
      stage = "catalog"
      unless ::DiscourseVsmod::CatalogEntry.available.exists?
        ::DiscourseVsmod::CatalogIndex.refresh
      end
      guardian = Guardian.new(User.find_by_email(args[:email]))
      digest = ::DiscourseVsmod::DailyDigest
      rows = digest.visible_rows(digest.entries_for(day), guardian)
      if rows.empty?
        recent =
          ::DiscourseVsmod::CatalogEntry
            .available
            .order(Arel.sql("published_at DESC NULLS LAST, id"))
            .limit(50)
        rows = digest.visible_rows(recent, guardian).first(5)
      end
      if rows.empty?
        raise ::DiscourseVsmod::Api::Error, I18n.t("vsmod.empty_index")
      end
      stage = "translation"
      translated =
        rows.map do |row|
          ::DiscourseVsmod::AiMetadata.prepare(row, args[:locale])
        end
      I18n.with_locale(args[:locale]) do
        stage = "delivery"
        message =
          ::DiscourseVsmod::DigestMailer.mod_digest(
            user,
            translated,
            "daily",
            day.iso8601,
            args[:email]
          )
        result = Email::Sender.new(message, "vsmod_test", user).send
        unless result.is_a?(EmailLog) && result.persisted?
          raise ::DiscourseVsmod::AiMetadata::Unavailable,
                I18n.t("vsmod.email_failed")
        end
      end
      Discourse.cache.write(status_key, "sent", expires_in: 30.minutes)
    rescue StandardError => error
      Rails.logger.error(
        "[discourse-vsmod] Test email #{args[:token]} failed during #{stage}: " \
          "#{error.class}: #{error.message}\n#{Array(error.backtrace).first(15).join("\n")}"
      )
      Discourse.cache.write(
        status_key,
        { status: "failed", stage: stage, error_class: error.class.name },
        expires_in: 30.minutes
      )
      raise
    end
  end
end
