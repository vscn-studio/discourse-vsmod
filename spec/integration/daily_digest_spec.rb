# frozen_string_literal: true

require "rails_helper"

RSpec.describe DiscourseVsmod::DailyDigest do
  fab!(:user)
  fab!(:category)
  let(:day) { described_class.zone.today - 1 }
  let(:entry) do
    DiscourseVsmod::CatalogEntry.create!(
      asset_id: 41,
      api_mod_id: 11,
      content_digest: "sample",
      payload: {
        "assetid" => 41,
        "name" => "Example",
        "summary" => "A farming mod",
        "tags" => []
      },
      published_at: Time.utc(day.year, day.month, day.day, 12),
      date_checked: true
    )
  end

  before do
    SiteSetting.vsmod_enabled = true
    SiteSetting.vsmod_category_id = category.id
    SiteSetting.vsmod_daily_email_enabled = true
    SiteSetting.vsmod_daily_email_hour = 0
    SiteSetting.vsmod_daily_email_include_server_tweaks = false
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set.new)
    allow(DiscourseVsmod::EmailPolicy).to receive(:allowed?).and_return(true)
  end

  it "excludes server tweaks by default and includes them when configured" do
    entry
    tweak = entry.dup
    tweak.update!(asset_id: 42, api_mod_id: 12)
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set[42])

    expect(described_class.entries_for(day).pluck(:asset_id)).to eq([41])
    SiteSetting.vsmod_daily_email_include_server_tweaks = true
    expect(described_class.entries_for(day).pluck(:asset_id)).to eq([41, 42])
  end

  it "skips a digest when the day only contains server tweaks" do
    entry
    user.user_option.update!(vsmod_daily_email: true)
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set[41])

    expect { described_class.schedule }.not_to change(
      DiscourseVsmod::Delivery,
      :count
    )
  end

  it "rechecks the category setting before delivering an already queued digest" do
    entry
    user.user_option.update!(vsmod_daily_email: true)
    SiteSetting.vsmod_daily_email_include_server_tweaks = true
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set[41])
    described_class.schedule
    delivery = DiscourseVsmod::Delivery.find_by!(user_id: user.id)
    SiteSetting.vsmod_daily_email_include_server_tweaks = false
    allow(Email::Sender).to receive(:new)

    DiscourseVsmod::DeliveryService.deliver(delivery.id)

    expect(delivery.reload.completed_at).to be_present
    expect(delivery.email_sent_at).to be_nil
    expect(Email::Sender).not_to have_received(:new)
  end

  it "queues one digest per opted-in user and day including projects without topics" do
    entry
    described_class.schedule
    expect(DiscourseVsmod::Delivery.count).to eq(0)
    user.user_option.update!(vsmod_daily_email: true)
    2.times { described_class.schedule }
    expect(DiscourseVsmod::Delivery.pluck(:user_id, :event_key)).to eq(
      [[user.id, "daily:#{day}"]]
    )
    expect(
      described_class
        .visible_rows(described_class.entries_for(day), user.guardian)
        .first
        .fetch("url")
    ).to end_with("/moddb?open=41")
    category.set_permissions(staff: :full)
    category.save!
    expect(
      described_class.visible_rows(
        described_class.entries_for(day),
        Guardian.new(user)
      )
    ).to be_empty
  end

  it "retries missing translations and rechecks a subsequent opt-out before sending" do
    entry
    user.user_option.update!(vsmod_daily_email: true)
    described_class.schedule
    delivery = DiscourseVsmod::Delivery.find_by!(user_id: user.id)
    allow(DiscourseVsmod::AiMetadata).to receive(:prepare).and_raise(
      DiscourseVsmod::AiMetadata::Unavailable
    )
    allow(Email::Sender).to receive(:new)
    expect {
      DiscourseVsmod::DeliveryService.deliver(delivery.id)
    }.to raise_error(DiscourseVsmod::AiMetadata::Unavailable)
    expect(delivery.reload.completed_at).to be_nil
    user.user_option.update!(vsmod_daily_email: false)
    DiscourseVsmod::DeliveryService.deliver(delivery.id)
    expect(delivery.reload.completed_at).to be_present
    expect(delivery.email_sent_at).to be_nil
    expect(Email::Sender).not_to have_received(:new)
  end

  it "renders localized multipart mail with native digest branding and scoped one-click headers" do
    row =
      entry.payload.merge(
        "summary" => "<b>translated text</b>",
        "modidstrs" => ["sample"],
        "url" => "#{Discourse.base_url}/moddb?open=41"
      )
    I18n.with_locale(:zh_CN) do
      mail =
        DiscourseVsmod::DigestMailer.mod_digest(
          user,
          [row],
          "daily",
          day.iso8601
        ).message
      expect(mail.subject).to include(day.iso8601)
      expect(mail.html_part.body.decoded).to include(
        "digest-header",
        "&lt;b&gt;translated text&lt;/b&gt;"
      )
      expect(mail.text_part.body.decoded).to include(
        row.fetch("url"),
        "<b>translated text</b>"
      )
      [mail.html_part, mail.text_part].each do |part|
        expect(part.body.decoded).to include("本期收录 1 个新模组", "模组 ID：sample")
      end
      expect(mail["List-Unsubscribe-Post"].value).to eq(
        "List-Unsubscribe=One-Click"
      )
    end
    key =
      UnsubscribeKey.find_by!(
        user_id: user.id,
        unsubscribe_key_type: "vsmod_daily"
      )
    user.user_option.update!(vsmod_daily_email: true, email_digests: true)
    DiscourseVsmod::EmailUnsubscriber.new(key).unsubscribe(
      "List-Unsubscribe" => "One-Click",
      :unsubscribe_all => true
    )
    expect(user.user_option.reload.vsmod_daily_email).to eq(false)
    expect(user.user_option.email_digests).to eq(true)
  end

  it "pairs notes and compatibility with each release in both versions of an update email" do
    row =
      entry.payload.merge(
        "url" => "#{Discourse.base_url}/moddb?open=41",
        "release_notes" => [
          {
            "label" => "sample 2.0",
            "game_versions" => "1.22",
            "excerpt" => "First fix\nSecond fix"
          },
          { "label" => "tools 1.0", "game_versions" => "1.21", "excerpt" => "" }
        ]
      )
    mail =
      DiscourseVsmod::DigestMailer.mod_digest(user, [row], "update").message
    expect(mail.subject).to include("Example")
    [mail.html_part, mail.text_part].each do |part|
      expect(part.body.decoded).to match(
        /sample 2\.0.*1\.22.*First fix.*Second fix.*tools 1\.0.*1\.21.*did not provide/m
      )
    end
    legacy =
      row.except("release_notes").merge(
        "versions" => "sample 1.0",
        "summary" => "Legacy notes"
      )
    mail =
      DiscourseVsmod::DigestMailer.mod_digest(user, [legacy], "update").message
    expect(mail.text_part.body.decoded).to include("sample 1.0", "Legacy notes")
  end
end
