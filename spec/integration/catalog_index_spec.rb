# frozen_string_literal: true

require "rails_helper"

RSpec.describe DiscourseVsmod::CatalogIndex do
  let(:row) do
    { "assetid" => 41, "modid" => 11, "name" => "Example", "tags" => [] }
  end

  before do
    stub_request(:get, "https://mods.vintagestory.at/api/mods").with(
      query: {
        orderby: "asset.created",
        orderdirection: "desc"
      }
    ).to_return(body: { statuscode: 200, mods: [row] }.to_json)
    allow(Jobs).to receive(:enqueue)
  end

  it "inserts and refreshes catalog rows with one updated_at assignment per upsert" do
    statements = []
    capture = ->(_name, _start, _finish, _id, payload) do
      statements << payload[:sql]
    end
    ActiveSupport::Notifications.subscribed(capture, "sql.active_record") do
      2.times { described_class.refresh }
    end

    expect(DiscourseVsmod::CatalogEntry.where(asset_id: 41).count).to eq(1)
    entry = DiscourseVsmod::CatalogEntry.find_by!(asset_id: 41)
    expect(entry.created_at).to be_present
    expect(entry.updated_at).to be_present
    upserts = statements.grep(/ON CONFLICT/)
    expect(upserts.size).to eq(2)
    upserts.each do |statement|
      expect(
        statement.split("DO UPDATE SET", 2).last.scan(/\bupdated_at"?\s*=/).size
      ).to eq(1)
    end
  end

  it "preserves creation dates and index metadata when reactivating an existing row" do
    created_at = 2.days.ago.change(usec: 0)
    published_at = 10.days.ago.change(usec: 0)
    entry =
      DiscourseVsmod::CatalogEntry.create!(
        asset_id: 41,
        api_mod_id: 10,
        payload: row.merge("name" => "Old name"),
        content_digest: "old",
        active: false,
        created_at: created_at,
        updated_at: created_at,
        published_at: published_at,
        date_checked: true,
        embedding_key: "configured-model",
        embedding_digest: "old-embedding"
      )
    removed =
      DiscourseVsmod::CatalogEntry.create!(
        asset_id: 42,
        api_mod_id: 12,
        payload: {
        },
        content_digest: "removed"
      )

    described_class.refresh

    entry.reload
    expect(entry.payload).to eq(row)
    expect(entry.api_mod_id).to eq(11)
    expect(entry.active).to eq(true)
    expect(entry.created_at).to eq_time(created_at)
    expect(entry.updated_at).to be > created_at
    expect(entry.published_at).to eq_time(published_at)
    expect(entry.date_checked).to eq(true)
    expect(entry.embedding_key).to eq("configured-model")
    expect(entry.embedding_digest).to eq("old-embedding")
    expect(removed.reload.active).to eq(false)
    expect(Jobs).to have_received(:enqueue).with(:vsmod_catalog_dates)
  end
end
