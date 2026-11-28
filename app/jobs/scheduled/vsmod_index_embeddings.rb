# frozen_string_literal: true

module ::Jobs
  class VsmodIndexEmbeddings < ::Jobs::Scheduled
    every 1.minute

    def execute(args)
      unless SiteSetting.vsmod_enabled &&
               ::DiscourseVsmod::SemanticCatalog.enabled?
        return
      end
      DistributedMutex.synchronize(
        "vsmod:embedding-index",
        validity: 30.minutes
      ) { ::DiscourseVsmod::SemanticCatalog.index_batch }
    end
  end
end
