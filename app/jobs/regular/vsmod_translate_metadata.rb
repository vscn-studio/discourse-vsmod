# frozen_string_literal: true

module ::Jobs
  class VsmodTranslateMetadata < ::Jobs::Base
    sidekiq_options queue: "low", retry: 3

    def execute(args)
      unless SiteSetting.vsmod_enabled && ::DiscourseVsmod::AiMetadata.enabled?
        return
      end
      ::DiscourseVsmod::AiMetadata.prepare(
        args[:row].deep_stringify_keys,
        args[:locale]
      )
      Discourse.redis.del(args[:queue_key])
    end
  end
end
