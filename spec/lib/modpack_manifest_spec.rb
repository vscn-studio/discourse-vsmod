# frozen_string_literal: true

require_relative "../unit_helper"
require_relative "../../lib/discourse_vsmod/modpack_manifest"
require_relative "../../lib/discourse_vsmod/modpack_post_revisor"

RSpec.describe DiscourseVsmod::ModpackManifest, vsmod_unit: true do
  let(:manifest) do
    {
      "modpackName" => "Example pack",
      "gameVersion" => "1.22.7",
      "modpackVersion" => "1.0.0",
      "modpackAuthors" => ["Example author"],
      "modpackTags" => ["Adventure"],
      "modpackDescription" => "A collection of mods.",
      "mods" => [
        { "modId" => "example", "version" => "1.2.3", "name" => "Example" }
      ]
    }
  end

  it "imports and exports MVL fields while removing local configuration" do
    input =
      manifest.merge(
        "command" => "private command",
        "mainAssembly" => "private.dll",
        "releasePath" => "private path"
      )
    input["mods"].first["pending"] = true
    normalized = described_class.normalize(input.to_json)
    expect(normalized["mods"]).to eq(
      manifest["mods"].map { |mod| mod.except("pending") }
    )
    expect(normalized.keys).not_to include(
      "command",
      "mainAssembly",
      "releasePath"
    )
    expect(described_class.normalize(normalized.to_json)).to eq(normalized)
  end

  it "preserves MVL localized names, summaries and descriptions" do
    input =
      manifest.merge(
        "modpackName[zh-CN]" => "示例整合包",
        "modpackSummary[en]" => "Example summary",
        "modpackDescription[zh_CN]" => "示例描述"
      )
    expect(described_class.normalize(input)).to include(
      input.slice(
        "modpackName[zh-CN]",
        "modpackSummary[en]",
        "modpackDescription[zh_CN]"
      )
    )
  end

  it "rejects duplicate IDs regardless of case" do
    manifest["mods"] << { "modId" => "EXAMPLE", "version" => "2.0.0" }
    expect { described_class.normalize(manifest) }.to raise_error(
      described_class::Invalid
    )
  end

  it "rejects incomplete, malformed and oversized manifests" do
    inputs = [
      "{",
      "[]",
      manifest.except("mods"),
      manifest.merge("mods" => []),
      manifest.merge("gameVersion" => ""),
      manifest.merge("modpackName" => []),
      manifest.merge("modpackAuthors" => "Author"),
      " " * (described_class::MAX_BYTES + 1)
    ]
    inputs.each do |input|
      expect { described_class.normalize(input) }.to raise_error(
        described_class::Invalid
      )
    end
  end

  it "requires a valid ID and pinned version for every mod" do
    [
      nil,
      {},
      { "modId" => "example", "version" => "" },
      { "modId" => "../example", "version" => "1.0.0" }
    ].each do |mod|
      expect {
        described_class.normalize(manifest.merge("mods" => [mod]))
      }.to raise_error(described_class::Invalid)
    end
  end

  it "permits only public HTTP(S) website links without credentials" do
    %w[
      javascript:alert(1)
      //example.com
      https://user:secret@example.com
    ].each do |url|
      expect {
        described_class.normalize(manifest.merge("modpackWebsite" => url))
      }.to raise_error(described_class::Invalid)
    end
    expect(
      described_class.normalize(
        manifest.merge("modpackWebsite" => "https://example.com/pack")
      )[
        "modpackWebsite"
      ]
    ).to eq("https://example.com/pack")
  end

  it "leaves omitted update metadata out of ordinary post revisions" do
    revisor =
      Class
        .new do
          def revise!(_editor, fields, _opts = {})
            fields
          end
          prepend DiscourseVsmod::ModpackPostRevisor
        end
        .new
    expect(revisor.revise!(nil, { raw: "Edited", vsmod_manifest: nil })).to eq(
      raw: "Edited"
    )
    expect(
      revisor.revise!(nil, { "raw" => "Edited", "vsmod_manifest" => nil })
    ).to eq("raw" => "Edited")
    expect(revisor.revise!(nil, { vsmod_manifest: manifest.to_json })).to eq(
      vsmod_manifest: manifest.to_json
    )
  end
end
