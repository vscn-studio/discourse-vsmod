# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Modpack publishing" do
  fab!(:user)
  fab!(:category)
  let(:manifest) do
    {
      "modpackName" => "Example modpack",
      "gameVersion" => "1.22.7",
      "modpackVersion" => "1.0.0",
      "modpackAuthors" => ["Example author"],
      "mods" => [{ "modId" => "example", "version" => "1.2.3" }],
      "modpackDescription" => "An example collection of compatible mods."
    }
  end

  before do
    SiteSetting.vsmod_enabled = true
    SiteSetting.vsmod_category_id = category.id
  end

  def publish
    post "/posts.json",
         params: {
           title: manifest["modpackName"],
           raw: manifest["modpackDescription"],
           category: category.id,
           vsmod_manifest: manifest.to_json
         }
    expect(response.status).to eq(200)
    Post.find(response.parsed_body["id"]).topic
  end

  it "publishes through the native composer endpoint as the current user" do
    sign_in(user)
    topic = publish
    expect(topic.user_id).to eq(user.id)
    expect(topic.custom_fields["vsmod_modpack"]["mods"]).to eq(manifest["mods"])
    get "/moddb/modpacks.json"
    expect(response.parsed_body["items"].first["topic_url"]).to eq(
      topic.relative_url
    )
    get "/moddb/modpacks/#{topic.id}/download"
    expect(JSON.parse(response.body)).to include(manifest)
  end

  it "uses the edited title and description when exporting" do
    sign_in(user)
    topic = publish
    put "/posts/#{topic.first_post.id}.json",
        params: {
          title: "Renamed example modpack",
          post: {
            raw: "Updated description for the example modpack.",
            vsmod_manifest: manifest.merge("modpackVersion" => "2.0.0").to_json
          }
        }
    expect(response.status).to eq(200)
    get "/moddb/modpacks/#{topic.id}/download"
    expect(JSON.parse(response.body)).to include(
      "modpackName" => "Renamed example modpack",
      "modpackVersion" => "2.0.0",
      "modpackDescription" => "Updated description for the example modpack."
    )
  end

  it "does not create a topic for an invalid manifest" do
    sign_in(user)
    expect do
      post "/posts.json",
           params: {
             title: manifest["modpackName"],
             raw: manifest["modpackDescription"],
             category: category.id,
             vsmod_manifest: manifest.merge("mods" => []).to_json
           }
    end.not_to change(Topic, :count)
    expect(response.status).to eq(400)
  end

  it "rejects importing for guests and strips local settings for signed-in users" do
    post "/moddb/modpacks/import.json", params: { manifest: manifest.to_json }
    expect(response.status).to eq(403)
    sign_in(user)
    post "/moddb/modpacks/import.json",
         params: {
           manifest:
             manifest.merge(
               "releasePath" => "private path",
               "command" => "private command"
             ).to_json
         }
    expect(response.status).to eq(200)
    expect(response.parsed_body["manifest"]).not_to have_key("releasePath")
    expect(response.parsed_body["manifest"]).not_to have_key("command")
  end

  it "hides unlisted and hidden topics from lists and downloads" do
    sign_in(user)
    topic = publish
    topic.first_post.update!(hidden: true)
    get "/moddb/modpacks.json"
    expect(response.parsed_body["items"]).to be_empty
    get "/moddb/modpacks/#{topic.id}/download"
    expect(response.status).to eq(404)
    topic.first_post.update!(hidden: false)
    topic.update!(visible: false)
    get "/moddb/modpacks.json"
    expect(response.parsed_body["items"]).to be_empty
    get "/moddb/modpacks/#{topic.id}/download"
    expect(response.status).to eq(404)
  end

  it "hides restricted and deleted modpacks from lists and downloads" do
    sign_in(user)
    topic = publish
    category.set_permissions(staff: :full)
    category.save!
    get "/moddb/modpacks.json"
    expect(response.parsed_body["items"]).to be_empty
    get "/moddb/modpacks/#{topic.id}/download"
    expect(response.status).to eq(404)

    category.set_permissions(everyone: :full)
    category.save!
    topic.trash!
    get "/moddb/modpacks.json"
    expect(response.parsed_body["items"]).to be_empty
    get "/moddb/modpacks/#{topic.id}/download"
    expect(response.status).to eq(404)
  end

  it "preserves metadata when a queued topic is approved" do
    sign_in(user)
    SiteSetting.approve_post_count = 100
    post "/posts.json",
         params: {
           title: manifest["modpackName"],
           raw: manifest["modpackDescription"],
           category: category.id,
           vsmod_manifest: manifest.merge("modpackName" => "").to_json
         }
    expect(response.status).to eq(200)
    expect(response.parsed_body["action"]).to eq("enqueued")
    reviewable = ReviewableQueuedPost.find_by!(target_created_by: user)
    expect(reviewable.payload["vsmod_manifest"]).to be_present
    result = reviewable.perform(Fabricate(:moderator), :approve_post)
    expect(result.success?).to eq(true)
    topic = result.created_post.topic
    expect(topic.user_id).to eq(user.id)
    expect(topic.custom_fields["vsmod_modpack"]).to include(manifest)
  end

  it "keeps the previous manifest and body when an edit contains invalid metadata" do
    sign_in(user)
    topic = publish
    put "/posts/#{topic.first_post.id}.json",
        params: {
          post: {
            raw: "This edit must be rolled back with the invalid metadata.",
            vsmod_manifest: manifest.merge("mods" => []).to_json
          }
        }
    expect(response.status).to eq(400)
    expect(topic.first_post.reload.raw).to eq(manifest["modpackDescription"])
    get "/moddb/modpacks/#{topic.id}/download"
    expect(JSON.parse(response.body)).to include(manifest)
  end

  it "validates metadata before a new topic enters the review queue" do
    sign_in(user)
    SiteSetting.approve_post_count = 100
    expect do
      post "/posts.json",
           params: {
             title: manifest["modpackName"],
             raw: manifest["modpackDescription"],
             category: category.id,
             vsmod_manifest: manifest.merge("mods" => []).to_json
           }
    end.not_to change(ReviewableQueuedPost, :count)
    expect(response.status).to eq(400)
  end

  it "uses native permissions when publishing and editing" do
    sign_in(user)
    topic = publish
    sign_in(Fabricate(:user))
    put "/posts/#{topic.first_post.id}.json",
        params: {
          post: {
            vsmod_manifest: manifest.to_json
          }
        }
    expect(response.status).to eq(403)
    category.set_permissions(everyone: :readonly, staff: :full)
    category.save!
    expect do
      post "/posts.json",
           params: {
             title: "Another example modpack",
             raw: manifest["modpackDescription"],
             category: category.id,
             vsmod_manifest: manifest.to_json
           }
    end.not_to change(Topic, :count)
    expect(response.status).to eq(422)
  end

  it "cannot attach a modpack to an existing reply" do
    sign_in(user)
    existing = Fabricate(:topic)
    expect do
      post "/posts.json",
           params: {
             topic_id: existing.id,
             raw: manifest["modpackDescription"],
             vsmod_manifest: manifest.to_json
           }
    end.not_to change(Post, :count)
    expect(response.status).to eq(400)
  end
end
