# frozen_string_literal: true

require "rails_helper"

RSpec.describe Jobs::VsmodTestEmail do
  fab!(:admin)
  let(:token) { "a" * 32 }
  let(:status_key) { "vsmod:test:#{admin.id}:#{token}" }
  let(:args) do
    { user_id: admin.id, token: token, email: "test@example.com", locale: "en" }
  end
  let(:row) { { "name" => "Example", "summary" => "A mod", "tags" => [] } }
  let(:sender) { instance_double(Email::Sender) }

  before do
    Discourse.cache.clear
    DiscourseVsmod::CatalogEntry.create!(
      asset_id: 41,
      api_mod_id: 11,
      content_digest: "sample",
      payload: row
    )
    allow(DiscourseVsmod::EmailPolicy).to receive(:allowed?).and_return(true)
    allow(DiscourseVsmod::DailyDigest).to receive(:entries_for).and_return([])
    allow(DiscourseVsmod::DailyDigest).to receive(:visible_rows).and_return(
      [row]
    )
    allow(DiscourseVsmod::AiMetadata).to receive(:prepare).and_return(row)
    allow(DiscourseVsmod::DigestMailer).to receive(:mod_digest)
    allow(Email::Sender).to receive(:new).and_return(sender)
    allow(Rails.logger).to receive(:error)
  end

  {
    "eligibility" => [User, :find_by],
    "catalog" => [DiscourseVsmod::DailyDigest, :entries_for],
    "translation" => [DiscourseVsmod::AiMetadata, :prepare],
    "delivery" => [DiscourseVsmod::DigestMailer, :mod_digest]
  }.each do |stage, (target, method)|
    it "reports and logs failures during #{stage}" do
      allow(target).to receive(method).and_raise(
        StandardError,
        "Diagnostic detail"
      )

      expect { described_class.new.execute(args) }.to raise_error(
        StandardError,
        "Diagnostic detail"
      )

      expect(Discourse.cache.read(status_key)).to eq(
        status: "failed",
        stage: stage,
        error_class: "StandardError"
      )
      expect(Rails.logger).to have_received(:error).with(
        a_string_including(token, stage, "StandardError: Diagnostic detail")
      )
    end
  end

  it "marks the test sent only after a persisted email log is returned" do
    log = EmailLog.new
    allow(log).to receive(:persisted?).and_return(true)
    allow(sender).to receive(:send).and_return(log)

    described_class.new.execute(args)

    expect(Discourse.cache.read(status_key)).to eq("sent")
  end

  it "records a delivery failure when the mail sender skips sending" do
    allow(sender).to receive(:send).and_return(nil)

    expect { described_class.new.execute(args) }.to raise_error(
      DiscourseVsmod::AiMetadata::Unavailable
    )

    expect(Discourse.cache.read(status_key)).to include(
      status: "failed",
      stage: "delivery"
    )
  end

  it "excludes server tweaks from the test email's recent-project fallback" do
    DiscourseVsmod::CatalogEntry.create!(
      asset_id: 42,
      api_mod_id: 12,
      content_digest: "tweak",
      payload: row
    )
    SiteSetting.vsmod_daily_email_include_server_tweaks = false
    allow(DiscourseVsmod::CatalogCategory).to receive(
      :server_tweak_ids
    ).and_return(Set[42])
    allow(DiscourseVsmod::DailyDigest).to receive(:visible_rows).with(
      [],
      anything
    ).and_return([])
    allow(DiscourseVsmod::DailyDigest).to receive(:visible_rows).with(
      a_kind_of(ActiveRecord::Relation),
      anything
    ) do |entries, _guardian|
      expect(entries.pluck(:asset_id)).to eq([41])
      [row]
    end
    log = EmailLog.new
    allow(log).to receive(:persisted?).and_return(true)
    allow(sender).to receive(:send).and_return(log)

    described_class.new.execute(args)

    expect(Discourse.cache.read(status_key)).to eq("sent")
  end
end
