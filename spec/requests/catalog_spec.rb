# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Vintage Story mod library" do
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
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set.new)
    stub_request(
      :get,
      %r{https://mods\.vintagestory\.at/api/mods(?:\?|\z)}
    ).to_return(body: { statuscode: 200, mods: [detail] }.to_json)
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 200, mod: detail }.to_json
    )
  end

  it "lets guests browse without creating any topics" do
    expect { get "/moddb/mods.json" }.not_to change(Topic, :count)
    expect(response.status).to eq(200)
    expect(response.parsed_body["items"].first["assetid"]).to eq(12_034)
    post "/moddb/projects/12034/topic.json"
    expect(response.status).to eq(403)
    expect(DiscourseVsmod::Project.count).to eq(0)
  end

  it "keeps the official name and ID for filtering after a tag has been translated" do
    stub_request(:get, "https://mods.vintagestory.at/api/tags").to_return(
      body: { statuscode: 200, tags: [{ tagid: 6, name: "Utility" }] }.to_json
    )
    stub_request(
      :get,
      "https://mods.vintagestory.at/api/gameversions"
    ).to_return(body: { statuscode: 200, gameversions: [] }.to_json)
    allow(DiscourseVsmod::AiMetadata).to receive(:enabled?).and_return(true)
    DiscourseVsmod::Translation.create!(
      locale: "en",
      source_digest: DiscourseVsmod::AiMetadata.digest("Utility"),
      translated_text: "Utilities"
    )
    get "/moddb/filters.json"
    expect(response.parsed_body["tags"]).to contain_exactly(
      include(
        "tagid" => 6,
        "name" => "Utility",
        "translated_name" => "Utilities"
      )
    )
    get "/moddb/mods.json"
    expect(response.parsed_body.fetch("items").first).to include(
      "source_tags" => ["Utility"],
      "tags" => ["Utilities"]
    )
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set[12_034])
    get "/moddb/tag", params: { name: "utility", asset_id: 12_034 }
    expect(response).to redirect_to("/moddb?category=server_tweaks&tags=6")
  end

  it "applies CDN changes to existing topics without syncing or changing translations" do
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    topic_id = response.parsed_body["topic_id"]
    project = DiscourseVsmod::Project.find_by!(topic_id: topic_id)
    snapshot = project.snapshot.deep_dup
    SiteSetting.vsmod_download_cdn_host = "https://cdn.example.com:8443/"
    get "/t/#{topic_id}.json"
    releases =
      response.parsed_body["post_stream"]["posts"].first["vsmod"]["releases"]
    expect(releases.map { |release| release["download_url"] }).to include(
      "https://cdn.example.com:8443/download/501/example.zip"
    )
    expect(project.reload.snapshot).to eq(snapshot)
    SiteSetting.vsmod_download_cdn_host = ""
    get "/t/#{topic_id}.json"
    releases =
      response.parsed_body["post_stream"]["posts"].first["vsmod"]["releases"]
    expect(releases.map { |release| release["download_url"] }).to include(
      "https://moddbcdn.vintagestory.at/example.zip?dl=1"
    )
  end

  it "translates a saved release independently and rejects changed or hidden content" do
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    project = DiscourseVsmod::Project.find_by!(asset_id: 12_034)
    SiteSetting.content_localization_enabled = true
    allow_any_instance_of(DiscourseVsmod::ContentTranslation).to receive(
      :can_request?
    ).and_return(true)
    stub_const(
      "DiscourseAi::Translation",
      Module.new do
        def self.credits_available_for_post_localization?
          true
        end
      end
    )
    stub_const(
      "DiscourseAi::Translation::PostRawTranslator",
      Class.new do
        def initialize(text:, target_locale:, post:)
        end

        def translate
          "已修复问题"
        end
      end
    )
    allow(DiscourseAi::Translation::PostRawTranslator).to receive(
      :new
    ).and_call_original
    get "/t/#{project.topic_id}.json"
    part =
      response.parsed_body.dig(
        "post_stream",
        "posts",
        0,
        "vsmod",
        "translation",
        "parts",
        "101"
      )
    params = { part: "101", digest: part.fetch("digest") }
    2.times do
      post "/moddb/projects/12034/translation.json", params: params
      expect(response.status).to eq(200)
      expect(response.parsed_body["cooked"]).to include("已修复问题")
    end
    expect(DiscourseAi::Translation::PostRawTranslator).to have_received(
      :new
    ).once
    get "/t/#{project.topic_id}.json"
    expect(
      response.parsed_body.dig(
        "post_stream",
        "posts",
        0,
        "vsmod",
        "translation",
        "parts",
        "101",
        "cooked"
      )
    ).to include("已修复问题")
    post "/moddb/projects/12034/translation.json",
         params: params.merge(digest: "old")
    expect(response.status).to eq(404)
    project.topic.first_post.update!(hidden: true)
    post "/moddb/projects/12034/translation.json", params: params
    expect(response.status).to eq(404)
  end

  it "returns unimported semantic matches and filters hidden topic mappings" do
    unimported = detail.merge("assetid" => 12_035, "modid" => 891)
    allow(DiscourseVsmod::SemanticCatalog).to receive(:search).with(
      "farming tools",
      category: nil
    ).and_return({ items: [unimported, detail] })
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    topic_id = response.parsed_body["topic_id"]
    get "/moddb/search-results.json", params: { q: "farming tools" }
    expect(response.status).to eq(200)
    expect(response.parsed_body["items"].map { |item| item["assetid"] }).to eq(
      [12_035, 12_034]
    )
    Topic.find(topic_id).first_post.update!(hidden: true)
    get "/moddb/search-results.json", params: { q: "farming tools" }
    expect(response.parsed_body["items"].pluck("assetid")).to eq([12_035])
    expect(response.parsed_body["items"].first["topic_url"]).to be_nil
  end

  it "rejects semantic result mapping when the AI integration is unavailable" do
    allow(DiscourseVsmod::SemanticCatalog).to receive(:enabled?).and_return(
      false
    )
    get "/moddb/search-results.json", params: { q: "farming tools" }
    expect(response.status).to eq(403)
  end

  it "passes the selected category to semantic search" do
    allow(DiscourseVsmod::SemanticCatalog).to receive(:search).with(
      "server tools",
      category: "server_tweaks"
    ).and_return({ items: [detail] })

    get "/moddb/search-results.json",
        params: {
          q: "server tools",
          category: "server_tweaks"
        }

    expect(response.status).to eq(200)
    expect(response.parsed_body["items"].pluck("assetid")).to eq([12_034])
    expect(DiscourseVsmod::SemanticCatalog).to have_received(:search).with(
      "server tools",
      category: "server_tweaks"
    )
  end

  it "does not expose semantic results from a restricted category" do
    allow(DiscourseVsmod::SemanticCatalog).to receive(:search).and_return(
      { items: [detail] }
    )
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    category.set_permissions(staff: :full)
    category.save!

    get "/moddb/search-results.json", params: { q: "farming tools" }

    expect(response.status).to eq(200)
    expect(response.parsed_body["items"]).to eq([])
  end

  it "persists the four release preferences on the mod topic" do
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    id = response.parsed_body.fetch("topic_id")
    [1, 2, 3, 0].each do |level|
      put "/moddb/projects/12034/subscription.json", params: { level: level }
      expect(response.status).to eq(200)
      get "/t/#{id}.json"
      expect(response.parsed_body.fetch("vsmod_subscription")).to eq(
        { "asset_id" => 12_034, "level" => level }
      )
    end
    expect(DiscourseVsmod::Subscription.where(user: user)).to be_empty
    put "/moddb/projects/12034/subscription.json", params: { level: 4 }
    expect(response.status).to eq(400)
    category.set_permissions(staff: :full)
    category.save!
    put "/moddb/projects/12034/subscription.json", params: { level: 3 }
    expect(response.status).to eq(403)
  end

  it "saves the daily email preference through the standard user update" do
    sign_in(user)
    put "/u/#{user.username}.json", params: { vsmod_daily_email: true }
    expect(response.status).to eq(200)
    expect(user.user_option.reload.vsmod_daily_email).to eq(true)
  end

  it "creates one bot topic per page and reuses it on subsequent clicks" do
    sign_in(user)
    expect { post "/moddb/projects/12034/topic.json" }.to change(
      DiscourseVsmod::Project,
      :count
    ).by(1)
    expect(response.status).to eq(201)
    topic_id = response.parsed_body["topic_id"]
    topic = Topic.find(topic_id)
    expect(topic.user_id).to eq(Discourse.system_user.id)
    expect(topic.category_id).to eq(category.id)
    expect(topic.first_post.raw).not_to include("example.zip?dl=1")
    expect(
      DiscourseVsmod::Project.find_by!(asset_id: 12_034).snapshot[
        "releases"
      ].map { |release| release["download_url"] }
    ).to include(a_string_including("example.zip?dl=1"))
    expect { post "/moddb/projects/12034/topic.json" }.not_to change(
      Topic,
      :count
    )
    expect(response.status).to eq(200)
    expect(response.parsed_body["topic_id"]).to eq(topic_id)
  end

  it "opens a new mod when the shared bot's daily topic quota is exhausted" do
    bot = Fabricate(:user, trust_level: TrustLevel[2], created_at: 1.week.ago)
    SiteSetting.vsmod_bot_username = bot.username
    SiteSetting.max_topics_per_day = 1
    SiteSetting.max_topics_in_first_day = 1
    sign_in(user)
    allow(RateLimiter).to receive(:disabled?).and_return(false)
    quota =
      Topic.new(user: bot, archetype: Archetype.default).limit_topics_per_day
    quota.performed!
    expect(quota.can_perform?).to eq(false)

    post "/moddb/projects/12034/topic.json"

    expect(response.status).to eq(201)
    expect(Topic.find(response.parsed_body.fetch("topic_id")).user_id).to eq(
      bot.id
    )
    expect(quota.can_perform?).to eq(false)
  ensure
    quota&.clear!
  end

  it "does not confuse the API record ID with the official page ID" do
    sign_in(user)
    post "/moddb/projects/890/topic.json"
    expect(response.status).to eq(404)
    expect(DiscourseVsmod::Project.count).to eq(0)
  end

  it "keeps pages with shared package identifiers in separate topics" do
    other = detail.merge("assetid" => 12_035, "modid" => 891)
    stub_request(:get, "https://mods.vintagestory.at/api/mods").to_return(
      body: { statuscode: 200, mods: [detail, other] }.to_json
    )
    stub_request(:get, "https://mods.vintagestory.at/api/mod/891").to_return(
      body: { statuscode: 200, mod: other }.to_json
    )
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    expect(response.status).to eq(201)
    first_topic_id = response.parsed_body["topic_id"]
    post "/moddb/projects/12035/topic.json"
    expect(response.status).to eq(201)
    expect(response.parsed_body["topic_id"]).not_to eq(first_topic_id)
    expect(DiscourseVsmod::Project.pluck(:asset_id)).to contain_exactly(
      12_034,
      12_035
    )
  end

  it "creates a topic for a page without package identifiers" do
    detail.delete("modidstrs")
    detail["releases"].each { |release| release["modidstr"] = nil }
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 200, mod: detail }.to_json
    )
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    expect(response.status).to eq(201)
    project = DiscourseVsmod::Project.find_by!(asset_id: 12_034)
    expect(project.snapshot["identifiers"]).to eq([])
    expect(project.topic.first_post.raw).not_to include("example.zip?dl=1")
    expect(
      project.snapshot["releases"].map { |release| release["download_url"] }
    ).to include(a_string_including("example.zip?dl=1"))
  end

  it "lets visitors with reply permission ask the bot to create a topic" do
    category.set_permissions(everyone: :create_post)
    category.save!
    expect(user.guardian.can_create_topic_on_category?(category)).to eq(false)
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    expect(response.status).to eq(201)
    expect(Topic.find(response.parsed_body["topic_id"]).user_id).to eq(
      Discourse.system_user.id
    )
  end

  it "rejects a detail response belonging to another page" do
    sign_in(user)
    stub_request(:get, "https://mods.vintagestory.at/api/mod/890").to_return(
      body: { statuscode: 200, mod: detail.merge("assetid" => 55) }.to_json
    )
    post "/moddb/projects/12034/topic.json"
    expect(response.status).to eq(503)
    expect(DiscourseVsmod::Project.count).to eq(0)
  end

  it "does not create in a category the visitor cannot access" do
    category.set_permissions(staff: :full)
    category.save!
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    expect(response.status).to eq(403)
    expect(DiscourseVsmod::Project.count).to eq(0)
  end

  it "does not disclose local URLs or reply counts for inaccessible topics" do
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    category.set_permissions(staff: :full)
    category.save!
    get "/moddb/mods.json"
    item = response.parsed_body["items"].first
    expect(item["topic_url"]).to be_nil
    expect(item["local_replies"]).to be_nil
    expect(item["topic_unavailable"]).to eq(true)
    expect { post "/moddb/projects/12034/topic.json" }.not_to change(
      Topic,
      :count
    )
    expect(response.status).to eq(404)
  end

  it "retains the mapping when its topic is hard deleted" do
    sign_in(user)
    post "/moddb/projects/12034/topic.json"
    project = DiscourseVsmod::Project.first
    Topic.where(id: project.topic_id).delete_all
    expect { post "/moddb/projects/12034/topic.json" }.not_to change(
      Topic,
      :count
    )
    expect(response.status).to eq(404)
    expect {
      DiscourseVsmod::Sync.new.refresh(project.asset_id)
    }.not_to raise_error
    expect(project.reload).to be_persisted
  end

  it "blocks endpoints when the plugin is disabled" do
    SiteSetting.vsmod_enabled = false
    get "/moddb/mods.json"
    expect(response.status).to eq(404)
  end
end
