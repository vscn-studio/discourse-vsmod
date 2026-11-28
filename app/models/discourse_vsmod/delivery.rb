# frozen_string_literal: true

module ::DiscourseVsmod
  class Delivery < ::ActiveRecord::Base
    self.table_name = "discourse_vsmod_deliveries"

    belongs_to :user
    belongs_to :project, optional: true
  end
end
