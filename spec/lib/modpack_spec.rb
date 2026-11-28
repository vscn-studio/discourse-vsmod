# frozen_string_literal: true

require_relative "../unit_helper"
require_relative "../../lib/discourse_vsmod/modpack_manifest"
require_relative "../../lib/discourse_vsmod/modpack"
require_relative "../../lib/discourse_vsmod/ai_metadata"

RSpec.describe DiscourseVsmod::Modpack, vsmod_unit: true do
  let(:release) do
    {
      "gameVersion" => "1.22.7",
      "modpackVersion" => "1.0.0",
      "mods" => [
        { "modId" => "EXAMPLE", "version" => "1.2.3" },
        { "modId" => "unknown", "version" => "2.0.0" }
      ]
    }
  end

  it "reads legacy releases and selects each version independently" do
    topic = double(custom_fields: { described_class::FIELD => release })
    expect(described_class.manifest(topic)).to eq("releases" => [release])
    expect(described_class.release(topic, nil)).to eq(release)
    newer = release.merge("modpackVersion" => "2.0.0")
    allow(topic).to receive(:custom_fields).and_return(
      described_class::FIELD => {
        "releases" => [newer, release]
      }
    )
    expect(described_class.release(topic, nil)).to eq(newer)
    expect(described_class.release(topic, "1.0.0")).to eq(release)
    expect { described_class.release(topic, "missing") }.to raise_error(
      Discourse::NotFound
    )
  end

  it "enriches pinned mods with translated cards and preserves unavailable IDs" do
    catalog = instance_double(DiscourseVsmod::Catalog)
    allow(DiscourseVsmod::Catalog).to receive(:new).and_return(catalog)
    allow(catalog).to receive(:all_projects).and_return(
      [
        vsmod_fixture.merge(
          "logo" => "javascript:alert(1)",
          "summary" => "A useful mod."
        )
      ]
    )
    allow(DiscourseVsmod::AiMetadata).to receive(:locale_for).with(
      nil
    ).and_return("zh_CN")
    translations = {
      DiscourseVsmod::AiMetadata.digest("Example project") => "示例模组"
    }
    allow(DiscourseVsmod::AiMetadata).to receive(:lookup).and_return(
      translations
    )
    allow(DiscourseVsmod::AiMetadata).to receive(:enqueue)

    cards = described_class.contents(release, nil)
    expect(cards.first).to include(
      "name" => "示例模组",
      "modId" => "EXAMPLE",
      "version" => "1.2.3",
      "author" => "ExampleAuthor",
      "summary" => "A useful mod.",
      "logo" => nil,
      "url" => "https://mods.vintagestory.at/show/mod/12034"
    )
    expect(cards.last).to include(
      "modId" => "unknown",
      "version" => "2.0.0",
      "url" => nil
    )
    expect(DiscourseVsmod::AiMetadata).to have_received(:enqueue).once
  end
end
