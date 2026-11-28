# frozen_string_literal: true

module ::DiscourseVsmod
  class EmailPolicy
    def self.allowed?(user, now: Time.now.utc, test: false)
      unless SiteSetting.vsmod_enabled && user && user.id.positive? &&
               user.active? && !user.staged? && !user.suspended?
        return false
      end
      if SiteSetting.disable_emails == "yes" || SiteSetting.private_email?
        return false
      end
      return false if SiteSetting.disable_emails == "non-staff" && !user.staff?
      if SiteSetting.must_approve_users? && !user.approved? && !user.staff?
        return false
      end
      if user.user_stat&.bounce_score.to_f >= SiteSetting.bounce_score_threshold
        return false
      end
      return true if test
      return false if user.user_option.unsubscribed_from_all?
      seen_at = user.last_seen_at || user.created_at
      days = SiteSetting.vsmod_email_max_inactive_days
      days = SiteSetting.suppress_digest_email_after_days if days == -1
      return false if days.positive? && seen_at < now - days.days
      threshold = now - SiteSetting.vsmod_email_activity_hours.hours
      case SiteSetting.vsmod_email_activity_mode
      when "away"
        seen_at <= threshold
      when "active"
        seen_at >= threshold
      else
        true
      end
    end
  end
end
