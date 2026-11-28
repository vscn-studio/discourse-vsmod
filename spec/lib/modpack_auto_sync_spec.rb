# frozen_string_literal: true

require_relative "../unit_helper"
require_relative "../../lib/discourse_vsmod/modpack_auto_sync"

RSpec.describe DiscourseVsmod::ModpackAutoSync, vsmod_unit: true do
  it "normalizes source rows and rejects malformed or duplicate IDs" do
    expect(
      described_class.normalize_mods(
        [
          { "modId" => "Example", "version" => "1.2.3", "name" => "Example" }
        ]
      )
    ).to eq(
      [{ "modId" => "Example", "version" => "1.2.3", "name" => "Example" }]
    )
    expect do
      described_class.normalize_mods(
        [
          { "modId" => "example", "version" => "1" },
          { "modId" => "EXAMPLE", "version" => "2" }
        ]
      )
    end.to raise_error(described_class::Error)
  end

  it "compares mod IDs and versions without depending on list order" do
    first = [
      { "modId" => "example", "version" => "1" },
      { "modId" => "other", "version" => "2" }
    ]
    second = first.reverse
    expect(described_class.same_mods?(first, second)).to eq(true)
    expect(described_class.same_mods?(first, [first.first])).to eq(false)
  end

  it "increments a daily release sequence" do
    date = Date.new(2026, 11, 29)
    releases = [
      { "modpackVersion" => "2026.1129.1" },
      { "modpackVersion" => "2026.1129.3" },
      { "modpackVersion" => "2026.1128.9" }
    ]
    expect(described_class.next_version(releases, date: date)).to eq(
      "2026.1129.4"
    )
  end

  it "previews a filtered list with the next date-based version" do
    allow(described_class).to receive(:fetch_mods).with(
      "https://api.example.com/api"
    ).and_return([{ "modId" => "example", "version" => "2.0.0" }])
    allow(described_class).to receive(:filter_mods).and_return(
      [{ "modId" => "example", "version" => "2.0.0" }]
    )
    allow(described_class).to receive(:next_version).and_return("2026.1129.2")

    expect(
      described_class.preview(
        "https://api.example.com/api",
        ["2026.1129.1"]
      )
    ).to eq(
      "mods" => [{ "modId" => "example", "version" => "2.0.0" }],
      "modpackVersion" => "2026.1129.2"
    )
  end

  it "rejects private and non-global addresses" do
    %w[127.0.0.1 10.0.0.1 169.254.1.1 224.0.0.1 ::1 fc00::1].each do |ip|
      expect(described_class.public_ip?(ip)).to eq(false)
    end
    expect(described_class.public_ip?("8.8.8.8")).to eq(true)
  end
end
