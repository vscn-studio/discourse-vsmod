# frozen_string_literal: true

module ::DiscourseVsmod
  class ContentTranslation
    class Unavailable < StandardError
    end

    def initialize(project, guardian)
      @project = project
      @guardian = guardian
      @locale = AiMetadata.locale_for(guardian.user).to_s
    end

    def for_display
      unless SiteSetting.content_localization_enabled && show_translation?
        return
      end

      keys = sources.transform_values { |text| digest(text) }
      cooked =
        Translation
          .where(locale: @locale, source_digest: keys.values.uniq)
          .pluck(:source_digest, :translated_text)
          .to_h
      {
        locale: @locale,
        can_request: can_request?,
        parts:
          keys.transform_values { |key| { digest: key, cooked: cooked[key] } }
      }
    end

    def can_request?
      unless @guardian.user && SiteSetting.content_localization_enabled &&
               defined?(::DiscourseAi::Translation::PostRawTranslator) &&
               ::DiscourseAi::Translation.enabled? &&
               ::DiscourseAi::Translation.locales.include?(@locale)
        return false
      end
      return true if @guardian.can_localize_content?
      topic = @project.topic
      if !topic.first_post.user_id.positive? &&
           !SiteSetting.ai_translation_include_bot_content
        return false
      end
      if ::DiscourseAi::Translation.respond_to?(:category_allowed?)
        ::DiscourseAi::Translation.category_allowed?(topic.category)
      else
        SiteSetting.respond_to?(:ai_translation_target_categories) &&
          SiteSetting
            .ai_translation_target_categories
            .split("|")
            .include?(topic.category_id.to_s)
      end
    end

    def translate(part, expected_digest)
      text = sources[part]
      if text.blank? || digest(text) != expected_digest
        raise Discourse::NotFound
      end
      Translation.fetch_text(@locale, expected_digest) do
        unless ::DiscourseAi::Translation.credits_available_for_post_localization?
          raise Unavailable
        end
        raw =
          ::DiscourseAi::Translation::PostRawTranslator.new(
            text: text,
            target_locale: @locale,
            post: @project.topic.first_post
          ).translate
        raise Unavailable if raw.blank?
        PrettyText.cook(raw, Content::COOK_OPTIONS)
      end
    end

    private

    def show_translation?
      if ContentLocalization.respond_to?(:automatically_translate?)
        ContentLocalization.automatically_translate?(@guardian)
      else
        !ContentLocalization.show_original?(@guardian)
      end
    end

    def sources
      snapshot = @project.snapshot
      parts = { "description" => snapshot["description_markdown"] }
      Array(snapshot["releases"]).each do |release|
        next unless release["release_id"].to_i.positive?
        parts[release["release_id"].to_s] = release["changelog_markdown"]
      end
      parts.compact_blank
    end

    def digest(text)
      "cooked-v1:#{AiMetadata.digest(text)}"
    end
  end
end
