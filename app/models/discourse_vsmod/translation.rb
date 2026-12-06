# frozen_string_literal: true

module ::DiscourseVsmod
  class Translation < ::ActiveRecord::Base
    self.table_name = "discourse_vsmod_translations"

    def self.fetch_text(locale, digest)
      DistributedMutex.synchronize(
        "vsmod:translation:#{locale}:#{digest}",
        validity: 5.minutes
      ) do
        key = { source_digest: digest, locale: locale }
        stored = find_by(key)
        next stored.translated_text if stored
        text = yield
        create_or_find_by!(key) do |record|
          record.translated_text = text
        end.translated_text
      end
    end
  end
end
