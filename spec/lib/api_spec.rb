# frozen_string_literal: true

require_relative "../unit_helper"

RSpec.describe DiscourseVsmod::Api, vsmod_unit: true do
  subject(:api) { described_class.new }

  let(:url) { "https://mods.vintagestory.at/api/mod/890" }

  it "fetches a numeric API project, independently of page and package IDs" do
    stub_request(:get, url).to_return(
      body: { statuscode: "200", mod: vsmod_fixture }.to_json
    )
    expect(api.detail(890)["assetid"]).to eq(12_034)
  end

  it "recognizes a JSON 404 even when the HTTP status is 200" do
    stub_request(:get, url).to_return(body: { statuscode: "404" }.to_json)
    expect { api.detail(890) }.to raise_error(described_class::NotFound)
  end

  it "rejects redirects rather than following arbitrary hosts" do
    stub_request(:get, url).to_return(
      status: 302,
      headers: {
        "Location" => "http://localhost/"
      }
    )
    expect { api.detail(890) }.to raise_error(described_class::Error)
  end

  it "rejects a mismatched numeric project ID" do
    stub_request(:get, url).to_return(
      body: {
        statuscode: 200,
        mod: vsmod_fixture.merge("modid" => 891)
      }.to_json
    )
    expect { api.detail(890) }.to raise_error(described_class::Error)
  end

  it "handles network failures and invalid JSON" do
    stub_request(:get, url).to_timeout
    expect { api.detail(890) }.to raise_error(described_class::Error)
    stub_request(:get, url).to_return(body: "not JSON")
    expect { api.detail(890) }.to raise_error(described_class::Error)
  end

  it "encodes repeated tag parameters" do
    request =
      stub_request(:get, "https://mods.vintagestory.at/api/mods").with(
        query: {
          "tagids" => %w[1 2]
        }
      ).to_return(body: { statuscode: 200, mods: [] }.to_json)
    api.get("mods", "tagids[]" => [1, 2])
    expect(request).to have_been_requested
  end
end
