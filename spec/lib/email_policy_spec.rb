# frozen_string_literal: true

require_relative "../unit_helper"
require_relative "../../lib/discourse_vsmod/email_policy"
require_relative "../../lib/discourse_vsmod/daily_digest"

RSpec.describe DiscourseVsmod::EmailPolicy do
  let(:now) { Time.utc(2026, 11, 28, 8) }
  let(:user) do
    double(
      id: 1,
      active?: true,
      staged?: false,
      suspended?: false,
      staff?: false,
      user_stat: double(bounce_score: 0),
      user_option: double(unsubscribed_from_all?: false),
      last_seen_at: now - 2.days
    )
  end

  before do
    allow(SiteSetting).to receive_messages(
      vsmod_enabled: true,
      disable_emails: "no",
      private_email?: false,
      must_approve_users?: false,
      bounce_score_threshold: 5,
      vsmod_email_max_inactive_days: -1,
      suppress_digest_email_after_days: 30,
      vsmod_email_activity_mode: "always",
      vsmod_email_activity_hours: 24
    )
  end

  it "applies recent activity and inherited inactivity limits at the boundaries" do
    expect(described_class.allowed?(user, now: now)).to eq(true)
    allow(SiteSetting).to receive(:vsmod_email_activity_mode).and_return(
      "active"
    )
    expect(described_class.allowed?(user, now: now)).to eq(false)
    allow(SiteSetting).to receive(:vsmod_email_activity_mode).and_return("away")
    expect(described_class.allowed?(user, now: now)).to eq(true)
    allow(user).to receive(:last_seen_at).and_return(now - 30.days - 1.second)
    expect(described_class.allowed?(user, now: now)).to eq(false)
    allow(SiteSetting).to receive(:vsmod_email_max_inactive_days).and_return(0)
    expect(described_class.allowed?(user, now: now)).to eq(true)
  end

  it "honors unsubscribe, bounce suppression and the site-wide email switch" do
    allow(user.user_option).to receive(:unsubscribed_from_all?).and_return(true)
    expect(described_class.allowed?(user, now: now)).to eq(false)
    expect(described_class.allowed?(user, now: now, test: true)).to eq(true)
    allow(user.user_stat).to receive(:bounce_score).and_return(5)
    expect(described_class.allowed?(user, now: now, test: true)).to eq(false)
    allow(SiteSetting).to receive(:disable_emails).and_return("yes")
    expect(described_class.allowed?(user, now: now, test: true)).to eq(false)
  end

  it "selects the previous local calendar day after the configured hour across DST" do
    allow(SiteSetting).to receive_messages(
      vsmod_daily_email_timezone: "America/New_York",
      vsmod_daily_email_hour: 8
    )
    expect(
      DiscourseVsmod::DailyDigest.date(Time.utc(2026, 11, 1, 12, 59))
    ).to be_nil
    expect(DiscourseVsmod::DailyDigest.date(Time.utc(2026, 11, 1, 13))).to eq(
      Date.new(2026, 10, 31)
    )
  end
end
