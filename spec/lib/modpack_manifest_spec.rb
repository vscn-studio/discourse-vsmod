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
  let(:catalog) do
    instance_double(
      DiscourseVsmod::Catalog,
      all_projects: [{ "modidstrs" => %w[example other] }]
    )
  end

  it "imports pinned mods and display names while removing local execution settings" do
    input =
      manifest.merge(
        "command" => "private command",
        "mainAssembly" => "private.dll",
        "releasePath" => "private path"
      )
    input["mods"].first["pending"] = true
    expect(described_class.mods(input.to_json)).to eq(
      [{ "modId" => "example", "version" => "1.2.3", "name" => "Example" }]
    )
    normalized = described_class.normalize(input.to_json)
    expect(normalized).to eq(
      "releases" => [
        {
          "gameVersion" => "1.22.7",
          "modpackVersion" => "1.0.0",
          "mods" => [
            { "modId" => "example", "version" => "1.2.3", "name" => "Example" }
          ]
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
      [{ "modId" => "example", "version" => "1.2.3", "name" => "Example" }]
    )
    expect(described_class.import(manifest.slice("mods"), catalog: catalog)).to eq(
      manifest.slice("mods")
    )
  end

  it "imports version metadata and local resources for subsequent upload" do
    input =
      manifest.merge(
        "modpackIcon" => "icon.png",
        "modConfigs" => [
          { "path" => "example/settings.json", "url" => "settings.json" }
        ]
      )
    expect(described_class.import(input, catalog: catalog)).to eq(
      input.slice(
        "mods",
        "gameVersion",
        "modpackVersion",
        "modpackIcon",
        "modConfigs"
      )
    )
    expect { described_class.normalize(input) }.to raise_error(
      described_class::Invalid
    )
  end

  it "imports local resource paths and leaves an unspecified game version for the editor" do
    [
      ["./配置.json", "配置.json"],
      ["C:\\Modpack\\图标.png", "图标.png"],
      ["file:///C:/Modpack/icon.png", "icon.png"],
      ["file:///C:/Modpack/%E5%9B%BE%E6%A0%87%20one.png", "图标 one.png"]
    ].each do |source, expected|
      input = manifest.merge("gameVersion" => nil, "modpackIcon" => source)
      result = described_class.import(input, catalog: catalog)
      expect(result["modpackIcon"]).to eq(expected)
      expect(result).not_to have_key("gameVersion")
    end
  end

  it "removes mod IDs absent from the official catalog during import" do
    input = manifest.merge(
      "mods" => [
        { "modId" => "example", "version" => "1.2.3" },
        { "modId" => "unlisted", "version" => "2.0.0" }
      ]
    )
    result = described_class.import(input, catalog: catalog)
    expect(result["mods"]).to eq(
      [{ "modId" => "example", "version" => "1.2.3" }]
    )
    expect(result["removedMods"]).to eq(["unlisted"])
  end

  it "validates and preserves automatic sync settings in each release" do
    release = manifest.merge(
      "autoSync" => {
        "enabled" => true,
        "url" => "https://api.example.com/api"
      }
    )
    expect(described_class.normalize(release)["releases"].first["autoSync"]).to eq(
      "enabled" => true,
      "url" => "https://api.example.com/api"
    )
    expect do
      described_class.normalize(
        release.merge("autoSync" => { "enabled" => true, "url" => "http://localhost/api" })
      )
    end.to raise_error(described_class::Invalid)
  end

  it "roundtrips uploaded and remote resources independently for each release" do
    first =
      manifest.merge(
        "iconUploadId" => 123,
        "modConfigs" => [
          { "path" => "example\\settings.json", "uploadId" => 124 }
        ]
      )
    second =
      manifest.merge(
        "modpackVersion" => "2.0.0",
        "modpackIcon" => "https://example.com/icon.png",
        "modConfigs" => [
          {
            "path" => "example.json",
            "url" => "https://example.com/settings.json"
          }
        ]
      )
    normalized = described_class.normalize("releases" => [first, second])
    expect(normalized["releases"][0]["modConfigs"][0]["path"]).to eq(
      "example/settings.json"
    )
    expect(normalized["releases"][1]).to include(
      second.slice("modpackIcon", "modConfigs")
    )
    expect(described_class.normalize(normalized.to_json)).to eq(normalized)
  end

  it "rejects unsafe or duplicate configuration paths and invalid resource references" do
    [
      "../config.json",
      "/config.json",
      "C:\\config.json",
      "a/./b",
      "a//b",
      "a/",
      "a\u0000.json"
    ].each do |path|
      expect { described_class.config_path(path) }.to raise_error(
        described_class::Invalid
      )
    end
    [0, -1, "123"].each do |id|
      expect {
        described_class.resources({ "iconUploadId" => id })
      }.to raise_error(described_class::Invalid)
    end
    %w[
      file:///tmp/icon.png
      javascript:alert(1)
      https://user:password@example.com/icon.png
    ].each do |url|
      expect {
        described_class.resources({ "modpackIcon" => url })
      }.to raise_error(described_class::Invalid)
    end
    expect do
      described_class.resources(
        {
          "modConfigs" => [
            { "path" => "Config.json", "uploadId" => 1 },
            { "path" => "config.json", "uploadId" => 2 }
          ]
        }
      )
    end.to raise_error(described_class::Invalid)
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
