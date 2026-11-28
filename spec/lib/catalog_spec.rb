# frozen_string_literal: true

require_relative "../unit_helper"

RSpec.describe DiscourseVsmod::Catalog, vsmod_unit: true do
  subject(:catalog) { described_class.new(api: api) }

  let(:api) { instance_double(DiscourseVsmod::Api) }

  before do
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set.new)
  end

  it "filters the category before counting and paginating, independently of side" do
    rows =
      (1..30).map do |id|
        { "assetid" => id, "modid" => id + 100, "side" => "server" }
      end
    allow(api).to receive(:get).and_return("mods" => rows)
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set[1, 2, 3])

    mods = catalog.list
    expect(mods[:total]).to eq(27)
    expect(mods[:items].pluck("assetid")).to eq((4..27).to_a)
    expect(catalog.list(page: 2)[:items].pluck("assetid")).to eq([28, 29, 30])
    tweaks = catalog.list(category: "server_tweaks")
    expect(tweaks[:total]).to eq(3)
    expect(tweaks[:items].pluck("assetid")).to eq([1, 2, 3])
    expect(catalog.list(category: "invalid")[:total]).to eq(27)
    expect(api).to have_received(:get).once
  end

  it "paginates pages without merging equal or missing package identifiers" do
    rows =
      (1..30).map do |id|
        {
          "assetid" => id,
          "modid" => id + 100,
          "modidstrs" => id.odd? ? ["shared"] : []
        }
      end
    allow(api).to receive(:get).with(
      "mods",
      { "orderby" => "lastreleased", "orderdirection" => "desc" }
    ).and_return("mods" => rows)
    expect(catalog.list[:items].size).to eq(24)
    result = catalog.list(page: 2)
    expect(result[:items].map { |row| row["assetid"] }).to eq((25..30).to_a)
    expect(result[:total]).to eq(30)
    expect(api).to have_received(:get).once
  end

  it "deduplicates only by official page ID" do
    rows = [vsmod_fixture, vsmod_fixture.merge("modid" => 999)]
    allow(api).to receive(:get).and_return("mods" => rows)
    expect(catalog.list[:total]).to eq(1)
  end

  it "resolves the page to its numeric API record" do
    allow(api).to receive(:get).with("mods").and_return(
      "mods" => [vsmod_fixture]
    )
    expect(catalog.find_asset(12_034)["modid"]).to eq(890)
    expect { catalog.find_asset(890) }.to raise_error(Discourse::NotFound)
  end

  it "whitelists and normalizes filters" do
    allow(api).to receive(:get).with(
      "mods",
      {
        "orderby" => "downloads",
        "orderdirection" => "desc",
        "text" => "hello",
        "tagids[]" => [2, 4],
        "author" => 77,
        "gv" => "1.21.0-rc.1"
      }
    ).and_return("mods" => [])
    catalog.list(
      q: " hello ",
      tags: "4,2,4,-1,bad",
      author_id: "77",
      game_version: "1.21.0-rc.1",
      sort: "downloads",
      limit: 1
    )
    expect(api).to have_received(:get).once
  end

  it "keeps a stale successful list during an upstream outage" do
    allow(api).to receive(:get).and_return("mods" => [vsmod_fixture])
    catalog.list
    allow(api).to receive(:get).and_raise(DiscourseVsmod::Api::Error)
    # Remove just the fresh entries; keep their historical fallbacks.
    Discourse.cache.delete_matched(/\Avsmod:[a-f0-9]{64}\z/)
    result = catalog.list
    expect(result[:stale]).to eq(true)
    expect(result[:items].first["assetid"]).to eq(12_034)
  end

  it "rejects malformed metadata with a recoverable API error" do
    allow(api).to receive(:get).with("tags").and_return("tags" => {})
    expect { catalog.filters }.to raise_error(DiscourseVsmod::Api::Error)
  end

  it "does not fetch all authors for an empty or short search" do
    allow(api).to receive(:get)
    expect(catalog.authors("a")).to eq([])
    expect(api).not_to have_received(:get)
  end
end
