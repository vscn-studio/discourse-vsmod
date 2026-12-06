# frozen_string_literal: true

require_relative "../unit_helper"
require_relative "../../lib/discourse_vsmod/ai_metadata"
require_relative "../../lib/discourse_vsmod/content_translation"

RSpec.describe DiscourseVsmod::ContentTranslation, vsmod_unit: true do
  subject(:translator) { described_class.new(project, guardian) }

  let(:guardian) do
    double(
      user: double(effective_locale: "zh_CN"),
      can_localize_content?: false
    )
  end
  let(:category) { double(id: 7) }
  let(:topic) do
    double(category: category, category_id: 7, first_post: double(user_id: -1))
  end
  let(:project) do
    double(
      topic: topic,
      snapshot: {
        "description_markdown" => "Original description"
      }
    )
  end
  let(:settings) do
    double(
      content_localization_enabled: true,
      ai_translation_include_bot_content: true
    )
  end
  let(:ai) do
    Module.new do
      def self.enabled? = true
      def self.locales = %w[zh_CN]
    end
  end

  before do
    stub_const("DiscourseAi::Translation", ai)
    stub_const("DiscourseAi::Translation::PostRawTranslator", Class.new)
    stub_const("DiscourseVsmod::ContentTranslation::SiteSetting", settings)
    stub_const("DiscourseVsmod::Translation", double(where: double(pluck: [])))
  end

  it "loads topics using the current translation preference and category scope" do
    localization = double(automatically_translate?: true)
    stub_const("ContentLocalization", localization)
    ai.define_singleton_method(:category_allowed?) do |category|
      category.id == 7
    end

    expect(translator.for_display).to include(
      locale: "zh_CN",
      can_request: true
    )
    allow(category).to receive(:id).and_return(8)
    expect(translator.for_display[:can_request]).to be(false)
    allow(localization).to receive(:automatically_translate?).with(
      guardian
    ).and_return(false)
    expect(translator.for_display).to be_nil
  end

  it "keeps the legacy original preference, category list and bot restrictions" do
    localization = double(show_original?: false)
    stub_const("ContentLocalization", localization)
    allow(settings).to receive(:ai_translation_target_categories).and_return(
      "7|9"
    )

    expect(translator.for_display[:can_request]).to be(true)
    allow(settings).to receive(:ai_translation_include_bot_content).and_return(
      false
    )
    expect(translator.for_display[:can_request]).to be(false)
    allow(localization).to receive(:show_original?).with(guardian).and_return(
      true
    )
    expect(translator.for_display).to be_nil
  end
end
