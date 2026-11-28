# frozen_string_literal: true

module ::Jobs
  class VsmodSyncProject < ::Jobs::Base
    def execute(args)
      return unless SiteSetting.vsmod_enabled
      ::DiscourseVsmod::Sync.new.refresh(args.fetch(:asset_id))
    ensure
      Discourse.redis.del("vsmod:sync-queued:#{args[:asset_id]}")
    end
  end
end
