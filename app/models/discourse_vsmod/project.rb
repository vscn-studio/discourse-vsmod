# frozen_string_literal: true

module ::DiscourseVsmod
  class Project < ActiveRecord::Base
    self.table_name = "discourse_vsmod_projects"

    belongs_to :topic, optional: true

    validates :asset_id, :api_mod_id, :topic_id, :content_digest, presence: true
    validates :asset_id, :topic_id, uniqueness: true

    def self.next_sync
      SiteSetting.vsmod_sync_interval_minutes.minutes.from_now
    end
  end
end
