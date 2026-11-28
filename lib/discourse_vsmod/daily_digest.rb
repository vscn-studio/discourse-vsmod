# frozen_string_literal: true

module ::DiscourseVsmod
  class DailyDigest
    def self.zone
      Time.find_zone(SiteSetting.vsmod_daily_email_timezone) ||
        Time.find_zone!("UTC")
    end

    def self.date(now = Time.now.utc)
      local = now.in_time_zone(zone)
      return if local.hour < SiteSetting.vsmod_daily_email_hour
      local.to_date - 1
    end

    def self.entries_for(date)
      start = zone.local(date.year, date.month, date.day)
      finish = start.advance(days: 1)
      eligible_entries.where(published_at: start...finish).order(
        :published_at,
        :asset_id
      )
    end

    def self.eligible_entries
      entries = CatalogEntry.available
      return entries if SiteSetting.vsmod_daily_email_include_server_tweaks
      CatalogCategory.filter(entries, "mods")
    end

    def self.schedule
      unless SiteSetting.vsmod_daily_email_enabled &&
               !SiteSetting.disable_digest_emails?
        return
      end
      day = date
      return unless day
      return if CatalogEntry.available.where(date_checked: false).exists?
      return if entries_for(day).empty?
      User
        .real
        .activated
        .not_staged
        .not_suspended
        .joins(:user_option)
        .where(user_options: { vsmod_daily_email: true })
        .where.not(
          id: Delivery.where(event_key: "daily:#{day.iso8601}").select(:user_id)
        )
        .find_each do |user|
          next unless EmailPolicy.allowed?(user)
          Delivery.create_or_find_by!(
            user_id: user.id,
            event_key: "daily:#{day.iso8601}"
          ) do |delivery|
            delivery.payload = { "kind" => "daily", "date" => day.iso8601 }
          end
        end
    end

    def self.visible_rows(entries, guardian)
      entries = entries.select(:asset_id, :payload).to_a
      can_open_project =
        guardian.can_see?(Category.find_by(id: SiteSetting.vsmod_category_id))
      projects =
        Project
          .where(asset_id: entries.map(&:asset_id))
          .includes(topic: :first_post)
          .index_by(&:asset_id)
      entries.filter_map do |entry|
        project = projects[entry.asset_id]
        next if project && !ModUpdates.visible?(project, guardian)
        next unless project || can_open_project
        entry.payload.merge(
          "url" =>
            (
              if project
                project.topic.url
              else
                "#{Discourse.base_url}/moddb?open=#{entry.asset_id}"
              end
            )
        )
      end
    end
  end
end
