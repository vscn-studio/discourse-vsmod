# frozen_string_literal: true

module ::Jobs
  class VsmodDeliver < ::Jobs::Base
    sidekiq_options queue: "low", retry: false

    def execute(args)
      ::DiscourseVsmod::DeliveryService.deliver(args[:delivery_id])
    end
  end
end
