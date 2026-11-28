# frozen_string_literal: true

module ::Jobs
  class VsmodCatalogMaintenance < ::Jobs::Scheduled
    every 5.minutes

    def execute(args)
      return unless SiteSetting.vsmod_enabled
      TopicCustomField
        .where(name: ::DiscourseVsmod::Modpack::FIELD)
        .where("value::jsonb #>> '{releases,0,autoSync,enabled}' = 'true'")
        .in_batches(of: 100) do |batch|
          batch.pluck(:topic_id).each do |topic_id|
            if Discourse.redis.set(
                 "vsmod:modpack-auto-sync-queued:#{topic_id}",
                 "1",
                 nx: true,
                 ex: 10.minutes.to_i
               )
              Jobs.enqueue(:vsmod_modpack_auto_sync, topic_id: topic_id)
            end
          end
        end
      if (
           SiteSetting.vsmod_daily_email_enabled ||
             ::DiscourseVsmod::SemanticCatalog.enabled?
         ) &&
           Discourse.redis.set(
             "vsmod:catalog-refresh",
             "1",
             nx: true,
             ex: 15.minutes.to_i
           )
        Jobs.enqueue(:vsmod_refresh_catalog)
      end
      ::DiscourseVsmod::Delivery
        .where(completed_at: nil)
        .where("next_attempt_at <= ?", Time.now.utc)
        .order(:next_attempt_at, :id)
        .limit(1000)
        .pluck(:id)
        .each do |id|
          # Release the claim after worker/queue failures and give other deliveries a turn.
          claimed =
            ::DiscourseVsmod::Delivery
              .where(id: id, completed_at: nil)
              .where("next_attempt_at <= ?", Time.now.utc)
              .update_all(next_attempt_at: 30.minutes.from_now)
          Jobs.enqueue(:vsmod_deliver, delivery_id: id) if claimed.positive?
        end
      ::DiscourseVsmod::Delivery.where(
        "completed_at < ?",
        90.days.ago
      ).delete_all
    end
  end
end
