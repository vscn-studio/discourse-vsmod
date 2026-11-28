# frozen_string_literal: true

module ::Jobs
  class VsmodModpackAutoSync < ::Jobs::Base
    def execute(args)
      ::DiscourseVsmod::ModpackAutoSync.refresh(args[:topic_id])
    ensure
      Discourse.redis.del("vsmod:modpack-auto-sync-queued:#{args[:topic_id]}")
    end
  end
end
