# frozen_string_literal: true

require_relative "../unit_helper"
require "yaml"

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
      Dir[File.expand_path("../../assets/javascripts/**/*.{js,gjs}", __dir__)]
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
end
