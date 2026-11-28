# frozen_string_literal: true

require "rails_helper"

RSpec.describe "ModDB email diagnostics" do
  fab!(:admin)
  let(:token) { "a" * 32 }
  let(:status_key) { "vsmod:test:#{admin.id}:#{token}" }

  before { SiteSetting.vsmod_enabled = true }

  it "returns the failed stage to the initiating administrator" do
    sign_in(admin)
    status = {
      status: "failed",
      stage: "translation",
      error_class: "DiscourseVsmod::AiMetadata::Unavailable"
    }
    Discourse.cache.write(status_key, status)

    get "/moddb/admin/test-email/#{token}.json"

    expect(response.status).to eq(200)
    expect(response.parsed_body).to eq(status.stringify_keys)
  end

  it "continues to read queued and sent statuses from older jobs" do
    sign_in(admin)
    %w[queued sent failed].each do |status|
      Discourse.cache.write(status_key, status)
      get "/moddb/admin/test-email/#{token}.json"
      expect(response.parsed_body).to eq("status" => status)
    end
  end

  it "does not expose another administrator's test status" do
    Discourse.cache.write(
      status_key,
      { status: "failed", stage: "translation" }
    )
    sign_in(Fabricate(:admin))

    get "/moddb/admin/test-email/#{token}.json"

    expect(response.parsed_body).to eq("status" => "failed")
  end

  it "requires administrator access" do
    sign_in(Fabricate(:user))
    get "/moddb/admin/test-email/#{token}.json"
    expect(response.status).to eq(403)
  end
end
