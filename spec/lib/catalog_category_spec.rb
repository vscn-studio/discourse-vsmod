# frozen_string_literal: true

require_relative "../unit_helper"

RSpec.describe DiscourseVsmod::CatalogCategory, vsmod_unit: true do
  let(:api) { instance_double(DiscourseVsmod::Api) }

  before do
    allow(DiscourseVsmod::Api).to receive(:new).and_return(api)
    allow(api).to receive(:server_tweak_paths).and_return(
      %w[/show/mod/12034 /custom-alias]
    )
    allow(api).to receive(:get).with("mods").and_return(
      "mods" => [
        vsmod_fixture,
        vsmod_fixture.merge(
          "assetid" => 12_035,
          "urlalias" => "custom-alias",
          "modidstrs" => []
        ),
        vsmod_fixture.merge(
          "assetid" => 12_036,
          "modidstrs" => ["custom-alias"],
          "side" => "server"
        )
      ]
    )
  end

  it "classifies by page ID or URL alias and caches the result" do
    2.times do
      expect(described_class.server_tweak_ids).to eq(Set[12_034, 12_035])
    end
    expect(api).to have_received(:server_tweak_paths).once
    expect(api).to have_received(:get).once
  end

  it "uses cached classifications during an official list outage" do
    described_class.server_tweak_ids
    Discourse.cache.delete_matched(/\Avsmod:[a-f0-9]{64}\z/)
    allow(api).to receive(:server_tweak_paths).and_raise(
      DiscourseVsmod::Api::Error
    )

    expect(described_class.server_tweak_ids).to eq(Set[12_034, 12_035])
  end

  it "keeps numeric page IDs even if the API catalog has not caught up" do
    allow(api).to receive(:server_tweak_paths).and_return(["/show/mod/12037"])

    expect(described_class.server_tweak_ids).to eq(Set[12_037])
  end

  it "raises when classification is unavailable without a successful cache" do
    allow(api).to receive(:server_tweak_paths).and_raise(
      DiscourseVsmod::Api::Error
    )

    expect { described_class.server_tweak_ids }.to raise_error(
      DiscourseVsmod::Api::Error
    )
  end
end
