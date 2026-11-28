# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Modpack publishing" do
  fab!(:user)
  fab!(:category)
  fab!(:modpack_category, :category)
  let(:manifest) do
    {
      "modpackName" => "Example modpack",
      "gameVersion" => "1.22.7",
      "modpackVersion" => "1.0.0",
      "modpackSummary" => "A concise modpack summary.",
      "modpackAuthors" => ["Example author"],
      "mods" => [{ "modId" => "example", "version" => "1.2.3" }],
      "modpackDescription" => "An example collection of compatible mods."
    }
  end

  before do
    SiteSetting.vsmod_enabled = true
    SiteSetting.vsmod_category_id = category.id
    SiteSetting.vsmod_modpack_category_id = modpack_category.id
  end

  def publish
    post "/posts.json",
         params: {
           title: manifest["modpackName"],
           raw: manifest["modpackDescription"],
           category: modpack_category.id,
           vsmod_manifest: manifest.to_json
         }
    expect(response.status).to eq(200)
    Post.find(response.parsed_body["id"]).topic
  end

  it "publishes through the native composer endpoint as the current user" do
    sign_in(user)
    topic = publish
    expect(topic.user_id).to eq(user.id)
    expect(topic.category_id).to eq(modpack_category.id)
    expect(
      topic.custom_fields["vsmod_modpack"]["releases"].first["mods"]
    ).to eq(manifest["mods"])
    get "/moddb/modpacks.json"
    expect(response.parsed_body["items"].first["topic_url"]).to eq(
      topic.relative_url
    )
    get "/moddb/modpacks/#{topic.id}/download"
    expect(JSON.parse(response.body)).to include(
      manifest.slice("mods", "gameVersion", "modpackVersion", "modpackName").merge(
        "modpackAuthors" => [user.username],
        "modpackTags" => [],
        "modpackSummary" => manifest["modpackSummary"]
      )
    )
    expect(response.headers["Content-Disposition"]).to include(
      "attachment",
      "modpack.json"
    )
  end

  it "filters modpacks and exposes facets and authors from visible topics" do
    sign_in(user)
    topic = publish
    tag = Fabricate(:tag)
    topic.tags = [tag]
    topic.save!

    get "/moddb/modpacks.json",
        params: {
          tags: tag.id,
          game_version: manifest["gameVersion"],
          author_id: user.id,
          sort: "downloads"
        }

    expect(response.status).to eq(200)
    expect(response.parsed_body["items"].map { |item| item["assetid"] }).to eq(
      [topic.id]
    )
    expect(response.parsed_body.dig("filters", "tags")).to include(
      "tagid" => tag.id,
      "name" => tag.name
    )
    expect(response.parsed_body.dig("filters", "gameversions")).to include(
      "name" => manifest["gameVersion"]
    )

    get "/moddb/modpacks/authors.json", params: { name: user.username }
    expect(response.parsed_body["authors"]).to include(
      "userid" => user.id,
      "name" => user.username
    )
  end

  it "adds a release through editing and downloads each pinned list independently" do
    sign_in(user)
    topic = publish
    put "/posts/#{topic.first_post.id}.json",
        params: {
          title: "Renamed example modpack",
          post: {
            raw: "Updated description for the example modpack.",
            vsmod_manifest: {
              "releases" => [
                manifest.merge(
                  "modpackVersion" => "2.0.0",
                  "mods" => [{ "modId" => "other", "version" => "4.0" }]
                ),
                manifest
              ]
            }.to_json
          }
        }
    expect(response.status).to eq(200)
    get "/moddb/modpacks/#{topic.id}/manifest.json?version=2.0.0"
    expect(JSON.parse(response.body)).to include(
      "modpackName" => "Renamed example modpack",
      "modpackVersion" => "2.0.0"
    )
    get "/moddb/modpacks/#{topic.id}/download.json?version=1.0.0"
    expect(JSON.parse(response.body)).to include(
      manifest.slice("mods", "gameVersion", "modpackVersion")
    )
    get "/moddb/modpacks/#{topic.id}/download.json?version=2.0.0"
    expect(JSON.parse(response.body)).to include(
      "mods" => [{ "modId" => "other", "version" => "4.0" }]
    )
    get "/moddb/modpacks/#{topic.id}/download.json?version=missing"
    expect(response.status).to eq(404)
  end

  it "counts manifest downloads per release for the topic details" do
    sign_in(user)
    topic = publish
    2.times { get "/moddb/modpacks/#{topic.id}/download.json" }
    expect(
      DiscourseVsmod::Modpack.stats(topic)["downloads"]
    ).to eq("1.0.0" => 2)
  end

  describe "anonymous access when login is required" do
    before do
      SiteSetting.login_required = true
      sign_in(user)
      @topic = publish
      sign_out
    end

    %w[manifest.json download].each do |endpoint|
      it "serves a public modpack through #{endpoint} without a browser session" do
        get "/moddb/modpacks/#{@topic.id}/#{endpoint}",
            params: {
              version: manifest["modpackVersion"]
            }

        expect(response.status).to eq(200)
        body = JSON.parse(response.body)
        expect(body["mods"]).to eq(manifest["mods"])
        if endpoint == "manifest.json"
          expect(body).to include(
            "modpackName" => manifest["modpackName"],
            "gameVersion" => manifest["gameVersion"],
            "modpackVersion" => manifest["modpackVersion"]
          )
        else
          expect(body).to include(
            manifest.slice("modpackName", "gameVersion", "modpackVersion")
          )
          expect(response.headers["Content-Disposition"]).to include(
            "attachment",
            "modpack.json"
          )
        end
      end

      it "checks topic visibility and versions for anonymous #{endpoint} requests" do
        path = "/moddb/modpacks/#{@topic.id}/#{endpoint}"
        get path, params: { version: "missing" }
        expect(response.status).to eq(404)

        @topic.first_post.update!(hidden: true)
        get path
        expect(response.status).to eq(404)
        @topic.first_post.update!(hidden: false)

        @topic.update!(visible: false)
        get path
        expect(response.status).to eq(404)
        @topic.update!(visible: true)

        modpack_category.set_permissions(staff: :full)
        modpack_category.save!
        get path
        expect(response.status).to eq(404)
        modpack_category.set_permissions(everyone: :full)
        modpack_category.save!

        @topic.trash!
        get path
        expect(response.status).to eq(404)
      end
    end

    it "requires login for the modpack list, contents and editor endpoints" do
      [
        "/moddb/modpacks.json",
        "/moddb/modpacks/#{@topic.id}/contents.json",
        "/moddb/modpacks/mods.json",
        "/moddb/modpacks/mods/12034/releases.json"
      ].each do |path|
        get path
        expect(response.status).to eq(403)
      end

      post "/moddb/modpacks/import.json", params: { manifest: manifest.to_json }
      expect(response.status).to eq(403)
      post "/moddb/modpacks/auto-sync/preview.json",
           params: { url: "https://api.example.com/api", versions: [] }
      expect(response.status).to eq(403)
    end
  end

  it "does not create a topic for an invalid manifest" do
    sign_in(user)
    expect do
      post "/posts.json",
           params: {
             title: manifest["modpackName"],
             raw: manifest["modpackDescription"],
             category: modpack_category.id,
             vsmod_manifest: manifest.merge("mods" => []).to_json
           }
    end.not_to change(Topic, :count)
    expect(response.status).to eq(400)
  end

  it "rejects importing for guests and strips local settings for signed-in users" do
    post "/moddb/modpacks/import.json", params: { manifest: manifest.to_json }
    expect(response.status).to eq(403)
    sign_in(user)
    catalog = instance_double(
      DiscourseVsmod::Catalog,
      all_projects: [{ "modidstrs" => ["example"] }]
    )
    allow(DiscourseVsmod::Catalog).to receive(:new).and_return(catalog)
    post "/moddb/modpacks/import.json",
         params: {
           manifest:
             manifest.merge(
               "releasePath" => "private path",
               "command" => "private command"
             ).to_json
         }
    expect(response.status).to eq(200)
    expect(response.parsed_body).to eq(
      manifest.slice("mods", "gameVersion", "modpackVersion")
    )
  end

  it "searches official names and IDs and returns pinned versions for the selected project" do
    project =
      JSON.parse(
        File.read(File.expand_path("../fixtures/project.json", __dir__))
      )
    catalog = instance_double(DiscourseVsmod::Catalog)
    allow(DiscourseVsmod::Catalog).to receive(:new).and_return(catalog)
    allow(catalog).to receive(:all_projects).and_return([project])
    allow(catalog).to receive(:find_asset).with(12_034).and_return(project)
    allow(DiscourseVsmod::Cache).to receive(:fetch).and_return(
      "data" => project
    )

    get "/moddb/modpacks/mods.json", params: { q: "exampletools" }
    expect(response.status).to eq(403)
    sign_in(user)
    get "/moddb/modpacks/mods.json", params: { q: "EXAMPLETOOLS" }
    expect(response.parsed_body["mods"]).to eq(
      [
        project
          .slice("assetid", "name", "author")
          .merge(
            "logo" =>
              DiscourseVsmod::Content.safe_url(
                project["logo"] || project["logofile"] ||
                  project["logofiledb"]
              ),
            "url" =>
              "https://mods.vintagestory.at/show/mod/#{project["assetid"].to_i}"
          )
      ]
    )
    get "/moddb/modpacks/mods/12034/releases.json"
    expect(response.status).to eq(200)
    expect(response.parsed_body["releases"]).to eq(
      [
        {
          "modId" => "example",
          "version" => "2.0.0-rc.1",
          "gameVersions" => ["1.21.0"]
        },
        {
          "modId" => "exampletools",
          "version" => "1.0.0",
          "gameVersions" => ["1.20.0"]
        }
      ]
    )
  end

  it "uploads configuration files using the forum's allowed file types" do
    config = Tempfile.new(%w[settings .cfg])
    config.write("enabled=true")
    config.rewind
    file = Rack::Test::UploadedFile.new(config.path, "text/plain")
    post "/moddb/modpacks/uploads.json", params: { file: file, kind: "config" }
    expect(response.status).to eq(403)
    sign_in(user)
    SiteSetting.authorized_extensions = "png"
    post "/moddb/modpacks/uploads.json", params: { file: file, kind: "config" }
    expect(response.status).to eq(422)
    SiteSetting.authorized_extensions = "png|cfg"
    post "/moddb/modpacks/uploads.json", params: { file: file, kind: "config" }
    expect(response.status).to eq(200)
    upload = Upload.find(response.parsed_body["id"])
    expect(UserUpload.exists?(user: user, upload: upload)).to eq(true)
    expect(upload.original_filename).to end_with(".cfg")
    post "/moddb/modpacks/uploads.json", params: { file: file, kind: "icon" }
    expect(response.status).to eq(400)
  ensure
    config.close!
  end

  it "pins uploads to each release and preserves reused icons when another release is removed" do
    sign_in(user)
    icon = Fabricate(:upload, user: user)
    config = Fabricate(:upload, user: user)
    manifest["iconUploadId"] = icon.id
    manifest["modConfigs"] = [
      { "path" => "example/settings.json", "uploadId" => config.id }
    ]
    topic = publish
    field = topic._custom_fields.find_by!(name: "vsmod_modpack")
    expect(
      UploadReference.where(target: field).pluck(:upload_id)
    ).to contain_exactly(icon.id, config.id)
    get "/moddb/modpacks/#{topic.id}/download"
    body = JSON.parse(response.body)
    expect(body["modpackIcon"]).to eq(
      DiscourseVsmod::ModpackResources.url(topic, icon.id)
    )
    expect(body["modConfigs"]).to eq(
      [
        {
          "path" => "example/settings.json",
          "url" => DiscourseVsmod::ModpackResources.url(topic, config.id)
        }
      ]
    )
    expect(body).not_to have_key("iconUploadId")
    release = manifest.except("modConfigs").merge("modpackVersion" => "2.0.0")
    # A staff editor can reuse an icon already attached by the author.
    sign_in(Fabricate(:admin))
    put "/posts/#{topic.first_post.id}.json",
        params: {
          post: {
            vsmod_manifest: { "releases" => [release] }.to_json
          }
        }
    expect(response.status).to eq(200)
    field = topic._custom_fields.find_by!(name: "vsmod_modpack")
    expect(UploadReference.where(target: field).pluck(:upload_id)).to eq(
      [icon.id]
    )
    get "/moddb/modpacks/#{topic.id}/resources/#{config.id}"
    expect(response.status).to eq(404)
  end

  it "rejects attaching another user's upload" do
    sign_in(user)
    manifest["iconUploadId"] = Fabricate(:upload).id
    expect do
      post "/posts.json",
           params: {
             title: manifest["modpackName"],
             raw: manifest["modpackDescription"],
             category: modpack_category.id,
             vsmod_manifest: manifest.to_json
           }
    end.not_to change(Topic, :count)
    expect(response.status).to eq(400)
  end

  it "serves only attached resources from visible modpacks without a login session" do
    SiteSetting.login_required = true
    sign_in(user)
    icon = Fabricate(:upload, user: user)
    manifest["iconUploadId"] = icon.id
    topic = publish
    fixture = file_from_fixtures("logo.png")
    allow(Discourse.store).to receive(:path_for).with(icon).and_return(
      fixture.path
    )
    sign_out
    path = "/moddb/modpacks/#{topic.id}/resources/#{icon.id}"
    get path
    expect(response.status).to eq(200)
    expect(response.headers["X-Content-Type-Options"]).to eq("nosniff")
    get "/moddb/modpacks/#{topic.id}/resources/#{Fabricate(:upload).id}"
    expect(response.status).to eq(404)
    modpack_category.set_permissions(staff: :full)
    modpack_category.save!
    get path
    expect(response.status).to eq(404)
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
    modpack_category.set_permissions(staff: :full)
    modpack_category.save!
    get "/moddb/modpacks.json"
    expect(response.parsed_body["items"]).to be_empty
    get "/moddb/modpacks/#{topic.id}/download"
    expect(response.status).to eq(404)

    modpack_category.set_permissions(everyone: :full)
    modpack_category.save!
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
           category: modpack_category.id,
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
    expect(topic.custom_fields["vsmod_modpack"]).to eq(
      DiscourseVsmod::ModpackManifest.normalize(manifest)
    )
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
    expect(JSON.parse(response.body)).to include(
      manifest.slice("mods", "gameVersion", "modpackVersion")
    )
  end

  it "validates metadata before a new topic enters the review queue" do
    sign_in(user)
    SiteSetting.approve_post_count = 100
    expect do
      post "/posts.json",
           params: {
             title: manifest["modpackName"],
             raw: manifest["modpackDescription"],
             category: modpack_category.id,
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
    modpack_category.set_permissions(everyone: :readonly, staff: :full)
    modpack_category.save!
    expect do
      post "/posts.json",
           params: {
             title: "Another example modpack",
             raw: manifest["modpackDescription"],
             category: modpack_category.id,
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
