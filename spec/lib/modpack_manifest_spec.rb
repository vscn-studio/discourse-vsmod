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

  it "imports only IDs and versions while removing metadata and local configuration" do
    input =
      manifest.merge(
        "command" => "private command",
        "mainAssembly" => "private.dll",
        "releasePath" => "private path"
      )
    input["mods"].first["pending"] = true
    expect(described_class.mods(input.to_json)).to eq(
      [{ "modId" => "example", "version" => "1.2.3" }]
    )
    normalized = described_class.normalize(input.to_json)
    expect(normalized).to eq(
      "releases" => [
        {
          "gameVersion" => "1.22.7",
          "modpackVersion" => "1.0.0",
          "mods" => [{ "modId" => "example", "version" => "1.2.3" }]
        }
      ]
    )
    expect(described_class.normalize(normalized.to_json)).to eq(normalized)
  end

  it "stores independent releases and rejects repeated modpack versions" do
    second =
      manifest.merge(
        "modpackVersion" => "2.0.0",
        "mods" => [{ "modId" => "other", "version" => "3.0" }]
      )
    result = described_class.normalize("releases" => [second, manifest])
    expect(result["releases"].map { |row| row["modpackVersion"] }).to eq(
      %w[2.0.0 1.0.0]
    )
    expect(result["releases"].map { |row| row["mods"].first["modId"] }).to eq(
      %w[other example]
    )
    expect {
      described_class.normalize("releases" => [manifest, manifest])
    }.to raise_error(described_class::Invalid)
  end

  it "accepts mod-list-only files without release metadata" do
    expect(described_class.mods(manifest.slice("mods"))).to eq(
      [{ "modId" => "example", "version" => "1.2.3" }]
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
      manifest.merge("modpackVersion" => ""),
      { "releases" => [] },
      { "releases" => [nil] },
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
