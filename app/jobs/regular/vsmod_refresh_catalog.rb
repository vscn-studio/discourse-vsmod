# frozen_string_literal: true

module ::Jobs
  class VsmodRefreshCatalog < ::Jobs::Base
    sidekiq_options queue: "low", retry: 5

    def execute(args)
      return unless SiteSetting.vsmod_enabled
      ::DiscourseVsmod::CatalogIndex.refresh
    end
  end
end
