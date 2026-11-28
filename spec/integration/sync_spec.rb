# frozen_string_literal: true

require "rails_helper"

RSpec.describe DiscourseVsmod::Sync do
  fab!(:user)
  fab!(:category)
  let(:detail) do
    JSON.parse(File.read(File.expand_path("../fixtures/project.json", __dir__)))
  end

  before do
    SiteSetting.vsmod_enabled = true
    SiteSetting.vsmod_category_id = category.id
    SiteSetting.vsmod_bot_username = "system"
    Discourse.cache.clear
    stub_request(:get, "https://mods.vintagestory.at/api/mods").to_return(
      body: { statuscode: 200, mods: [detail] }.to_json
    )
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 200, mod: detail }.to_json
    )
    DiscourseVsmod::Importer.new(user).open(12_034)
  end

  let(:project) { DiscourseVsmod::Project.find_by!(asset_id: 12_034) }

  it "updates only the first post without bumping or removing local replies" do
    reply =
      PostCreator.create!(
        user,
        topic_id: project.topic_id,
        raw: "A local comment to preserve."
      )
    topic = project.topic.reload
    bumped_at = topic.bumped_at
    detail["text"] = "<p>A changed official introduction. Hello @system.</p>"
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 200, mod: detail }.to_json
    )
    expect { described_class.new.refresh(12_034) }.not_to change(
      Notification,
      :count
    )
    expect(project.reload.last_error).to be_nil
    expect(topic.first_post.reload.raw).to include(
      "A changed official introduction."
    )
    expect(topic.reload.bumped_at).to eq_time(bumped_at)
    expect(reply.reload.raw).to eq("A local comment to preserve.")
    refreshed_post = Post.find(topic.first_post.id)
    expect(refreshed_post.raw_mentions).to eq([])
    expect(refreshed_post.cook(refreshed_post.raw)).not_to match(
      /class=["']mention/
    )
  end

  it "repairs legacy post templates even when the upstream digest matches" do
    content = DiscourseVsmod::Content.new(detail)
    post = project.topic.first_post
    legacy_raw =
      content.raw.sub(
        "\n\n[",
        "\n\n## Download files\n\n- Old generated download\n\n["
      )
    post.update!(raw: legacy_raw)
    localization = Fabricate(:post_localization, post: post)
    translated_raw = localization.raw
    translated_cooked = localization.cooked
    expect(project.content_digest).to eq(content.digest)

    described_class.new.refresh(12_034)

    expect(project.reload.last_error).to be_nil
    expect(post.reload.raw).to eq(content.raw)
    expect(localization.reload.raw).to eq(translated_raw)
    expect(localization.cooked).to eq(translated_cooked)
  end

  it "refreshes counters without creating a revision" do
    version = project.topic.first_post.version
    detail["downloads"] = 999
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 200, mod: detail }.to_json
    )
    described_class.new.refresh(12_034)
    expect(project.reload.snapshot["downloads"]).to eq(999)
    expect(project.topic.first_post.reload.version).to eq(version)
  end

  it "updates shared labels after the site language changes" do
    SiteSetting.default_locale = "zh_CN"
    I18n.with_locale(:en) { described_class.new.refresh(12_034) }
    expect(project.reload.last_error).to be_nil
    expect(project.topic.first_post.reload.raw).to include("作者：ExampleAuthor")
    expect(project.topic.reload.title).to end_with(" · 模组库 #12034")
  end

  it "updates changelog translation input while preserving existing translations" do
    post = project.topic.first_post
    localization = Fabricate(:post_localization, post: post)
    translated_raw = localization.raw
    translated_cooked = localization.cooked
    detail["releases"][0]["changelog"] = "<p>A corrected changelog.</p>"
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 200, mod: detail }.to_json
    )
    described_class.new.refresh(12_034)
    expect(project.reload.last_error).to be_nil
    expect(
      project.snapshot["releases"].find do |release|
        release["release_id"] == 101
      end[
        "changelog_cooked"
      ]
    ).to include("A corrected changelog.")
    expect(post.reload.raw).to include("> A corrected changelog.")
    expect(localization.reload.raw).to eq(translated_raw)
    expect(localization.cooked).to eq(translated_cooked)
  end

  it "marks a missing source unavailable while retaining local content" do
    raw = project.topic.first_post.raw
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 404 }.to_json
    )
    described_class.new.refresh(12_034)
    expect(project.reload.source_available).to eq(false)
    expect(project.topic.first_post.reload.raw).to eq(raw)
  end

  it "keeps the last good snapshot after a transient error or identity mismatch" do
    snapshot = project.snapshot
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_timeout
    described_class.new.refresh(12_034)
    expect(project.reload.snapshot).to eq(snapshot)
    expect(project.source_available).to eq(true)
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 200, mod: detail.merge("assetid" => 123) }.to_json
    )
    described_class.new.refresh(12_034)
    expect(project.reload.snapshot).to eq(snapshot)
    expect(project.last_error).to eq("Project page mismatch")
  end

  it "does not fetch or restore moderated content" do
    api = instance_spy(DiscourseVsmod::Api)
    sync = described_class.new(api: api)
    post = project.topic.first_post
    post.update!(locked: true)
    sync.refresh(12_034)
    expect(post.reload.locked).to eq(true)
    post.update!(locked: false, hidden: true)
    sync.refresh(12_034)
    post.update!(hidden: false)
    project.topic.update!(closed: true)
    sync.refresh(12_034)
    project.topic.update!(closed: false, archived: true)
    sync.refresh(12_034)
    project.topic.update!(archived: false, visible: false)
    sync.refresh(12_034)
    project.topic.update!(visible: true, deleted_at: Time.now.utc)
    sync.refresh(12_034)
    expect(api).not_to have_received(:detail)
  end
end
