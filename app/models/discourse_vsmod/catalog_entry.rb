# frozen_string_literal: true

module ::DiscourseVsmod
  class CatalogEntry < ::ActiveRecord::Base
    self.table_name = "discourse_vsmod_catalog_entries"

    scope :available, -> { where(active: true) }

    def self.digest_for(row)
      Digest::SHA256.hexdigest(search_text(row))
    end

    def self.search_text(row)
      [
        row["name"],
        row["summary"],
        row["author"],
        *Array(row["tags"]),
        *Array(row["modidstrs"])
      ].compact.join("\n")
    end
  end
end
