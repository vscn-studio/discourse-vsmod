# frozen_string_literal: true

module ::Jobs
  class VsmodCatalogDates < ::Jobs::Base
    sidekiq_options queue: "low", retry: 5

    def execute(args)
      return unless SiteSetting.vsmod_enabled
      ::DiscourseVsmod::CatalogIndex.refresh_dates
    end
  end
end
