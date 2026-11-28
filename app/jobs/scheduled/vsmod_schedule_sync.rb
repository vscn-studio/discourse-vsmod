# frozen_string_literal: true

module ::Jobs
  class VsmodScheduleSync < ::Jobs::Scheduled
    every 5.minutes

    def execute(args)
      return unless SiteSetting.vsmod_enabled
      ::DiscourseVsmod::Project
        .where("next_sync_at <= ?", Time.now.utc)
        .in_batches(of: 100) do |batch|
          batch
            .pluck(:asset_id)
            .each do |asset_id|
              if Discourse.redis.set(
                   "vsmod:sync-queued:#{asset_id}",
                   "1",
                   nx: true,
                   ex: 10.minutes.to_i
                 )
                Jobs.enqueue(:vsmod_sync_project, asset_id: asset_id)
              end
            end
        end
    end
  end
end
