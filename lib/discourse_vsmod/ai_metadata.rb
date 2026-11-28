# frozen_string_literal: true

module ::DiscourseVsmod
  class AiMetadata
    class Unavailable < StandardError
    end

    def self.enabled?
      defined?(::DiscourseAi::Translation::ShortTextTranslator) &&
        SiteSetting.discourse_ai_enabled &&
        SiteSetting.ai_translation_enabled &&
        ::DiscourseAi::Translation.enabled?
    end

    def self.locale_for(user)
      user&.effective_locale || I18n.locale.to_s
    end

    def self.digest(text)
      Digest::SHA256.hexdigest(text.to_s)
    end

    def self.fields(row)
      [row["name"], row["summary"], *Array(row["tags"])].compact
        .map(&:to_s)
        .reject(&:blank?)
        .uniq
    end

    def self.lookup(rows, locale)
      return unless enabled?
      digests =
        rows.flat_map { |row| fields(row) }.uniq.map { |text| digest(text) }
      Translation
        .where(locale: locale, source_digest: digests)
        .pluck(:source_digest, :translated_text)
        .to_h
    end

    def self.cached(row, translated)
      return row, false unless translated
      texts = fields(row)
      lookup = ->(text) { translated[digest(text)] || text }
      [
        row.merge(
          "name" => lookup.call(row["name"]),
          "summary" => lookup.call(row["summary"]),
          "tags" => Array(row["tags"]).map(&lookup)
        ),
        texts.any? { |text| !translated.key?(digest(text)) }
      ]
    end

    def self.prepare(row, locale)
      translations = lookup([row], locale)
      raise Unavailable, I18n.t("vsmod.ai_required") unless translations
      fields(row).each do |text|
        source_digest = digest(text)
        next if translations.key?(source_digest)
        DistributedMutex.synchronize(
          "vsmod:translation:#{locale}:#{source_digest}",
          validity: 5.minutes
        ) do
          stored =
            Translation.find_by(source_digest: source_digest, locale: locale)
          if stored
            translations[source_digest] = stored.translated_text
            next
          end
          unless ::DiscourseAi::Translation.credits_available_for_agent_ids?(
                   [SiteSetting.ai_translation_short_text_translator_agent]
                 )
            raise Unavailable, I18n.t("vsmod.translation_failed")
          end
          result =
            ::DiscourseAi::Translation::ShortTextTranslator.new(
              text: text,
              target_locale: locale
            ).translate
          raise Unavailable, I18n.t("vsmod.translation_failed") if result.blank?
          Translation.create!(
            source_digest: source_digest,
            locale: locale,
            translated_text: result
          )
          translations[source_digest] = result
        end
      end
      cached(row, translations).first
    end

    def self.enqueue(row, locale)
      key = "vsmod:translate:#{locale}:#{CatalogEntry.digest_for(row)}"
      return unless Discourse.redis.set(key, "1", nx: true, ex: 5.minutes.to_i)
      Jobs.enqueue(
        :vsmod_translate_metadata,
        row: row.slice("name", "summary", "tags"),
        locale: locale,
        queue_key: key
      )
    end
  end
end
