# frozen_string_literal: true

module ::DiscourseVsmod
  class Subscription < ::ActiveRecord::Base
    self.table_name = "discourse_vsmod_subscriptions"

    belongs_to :user
    belongs_to :project
    validates :level, inclusion: { in: 1..3 }
  end
end
