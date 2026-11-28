# frozen_string_literal: true

require_relative "../unit_helper"
require "yaml"
require_relative "../../lib/discourse_vsmod/site_setting_labels"

RSpec.describe DiscourseVsmod, vsmod_unit: true do
  def translations(group, locale)
    YAML.safe_load(
      File.read(
        File.expand_path("../../config/locales/#{group}.#{locale}.yml", __dir__)
      )
    ).fetch(locale)
  end

  def translation_entries(value, prefix = nil)
    return { prefix => value } unless value.is_a?(Hash)
    value.each_with_object({}) do |(key, child), entries|
      # Chinese only needs "other"; English also needs the singular form.
      next if key == "one" && value.key?("other")
      entries.merge!(
        translation_entries(child, [prefix, key].compact.join("."))
      )
    end
  end

  %w[client server].each do |group|
    it "provides matching #{group} keys and interpolation arguments in both languages" do
      english = translation_entries(translations(group, "en"))
      chinese = translation_entries(translations(group, "zh_CN"))
      expect(chinese.keys.sort).to eq(english.keys.sort)
      english.each do |key, text|
        expect(text).to be_a(String)
        expect(chinese.fetch(key)).to be_a(String)
        expect(chinese.fetch(key)).not_to be_empty
        expect(chinese.fetch(key).scan(/%\{(\w+)\}/).flatten.sort).to eq(
          text.scan(/%\{(\w+)\}/).flatten.sort
        ),
        "Interpolation mismatch for #{key}"
      end
    end
  end

  it "provides every literal client translation referenced by the interface" do
    files =
      %w[assets admin/assets].flat_map do |directory|
        Dir[
          File.expand_path(
            "../../#{directory}/javascripts/**/*.{js,gjs}",
            __dir__
          )
        ]
      end
    keys =
      files
        .flat_map do |file|
          File.read(file).scan(/["'](vsmod\.[a-z_.]+)["']/).flatten
        end
        .uniq
    %w[en zh_CN].each do |locale|
      entries = translation_entries(translations("client", locale))
      keys.each do |key|
        expect(
          entries.key?("js.#{key}") || entries.key?("js.#{key}.other")
        ).to eq(true),
        "Missing #{locale} translation: #{key}"
      end
    end
  end

  it "uses localized product names in the catalog and native plugin settings" do
    {
      "en" => "VintageStory ModDB",
      "zh_CN" => "复古物语模组库"
    }.each do |locale, name|
      entries = translation_entries(translations("client", locale))
      expect(entries.fetch("js.vsmod.title")).to eq(name)
      expect(
        entries.fetch("admin_js.admin.site_settings.categories.vsmod")
      ).to eq(name)
    end
    settings =
      YAML.safe_load(
        File.read(File.expand_path("../../config/settings.yml", __dir__))
      )
    expect(settings.fetch("vsmod")).to have_key("vsmod_enabled")
  end

  it "provides localized titles and descriptions for every plugin setting" do
    settings =
      YAML.safe_load(
        File.read(File.expand_path("../../config/settings.yml", __dir__))
      ).fetch("vsmod")
    %w[en zh_CN].each do |locale|
      entries = translation_entries(translations("server", locale))
      settings.each_key do |key|
        expect(entries.fetch("vsmod.settings.#{key}")).not_to be_empty
        expect(entries.fetch("site_settings.#{key}")).not_to be_empty
      end
    end
  end

  it "uses the current locale for plugin setting titles and delegates other titles" do
    settings_class =
      Class.new do
        def self.humanized_names(name)
          "Original #{name}"
        end
      end
    settings_class.singleton_class.prepend(DiscourseVsmod::SiteSettingLabels)
    %w[zh_CN en zh_CN].each do |locale|
      I18n.with_locale(locale) do
        expect(settings_class.humanized_names(:vsmod_enabled)).to eq(
          translations("server", locale).dig(
            "vsmod",
            "settings",
            "vsmod_enabled"
          )
        )
        expect(settings_class.humanized_names(:title)).to eq("Original title")
      end
    end
  end
end
