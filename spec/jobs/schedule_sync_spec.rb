# frozen_string_literal: true

require "rails_helper"

RSpec.describe Jobs::VsmodScheduleSync do
  it "queues due projects only once while a job is pending" do
    SiteSetting.vsmod_enabled = true
    post = Fabricate(:post)
    project =
      DiscourseVsmod::Project.create!(
        asset_id: 10,
        api_mod_id: 20,
        topic_id: post.topic_id,
        content_digest: "example",
        next_sync_at: 1.minute.ago
      )
    Discourse.redis.del("vsmod:sync-queued:10")
    allow(Jobs).to receive(:enqueue)
    2.times { described_class.new.execute({}) }
    expect(Jobs).to have_received(:enqueue).with(
      :vsmod_sync_project,
      asset_id: project.asset_id
    ).once
  ensure
    Discourse.redis.del("vsmod:sync-queued:10")
  end

  it "does not schedule when disabled" do
    SiteSetting.vsmod_enabled = false
    allow(Jobs).to receive(:enqueue)
    described_class.new.execute({})
    expect(Jobs).not_to have_received(:enqueue)
  end
end
