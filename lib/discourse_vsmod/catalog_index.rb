# frozen_string_literal: true

module ::DiscourseVsmod
  class CatalogIndex
    def self.refresh
      DistributedMutex.synchronize("vsmod:catalog-index") do
        rows =
          Api.new.get("mods", orderby: "asset.created", orderdirection: "desc")[
            "mods"
          ]
        unless rows.is_a?(Array) && rows.present? &&
                 rows.all? { |row|
                   row.is_a?(Hash) && row["assetid"].to_i.positive? &&
                     row["modid"].to_i.positive?
                 }
          raise Api::Error, "Invalid full ModDB catalog"
        end
        now = Time.now.utc
        # A project's last release cannot predate its creation. The official list
        # is sorted by creation, so subsequent entries are also outside the digest window.
        historical = false
        cutoff = 4.days.ago.utc.strftime("%Y-%m-%d")
        entries =
          rows
            .uniq { |row| row["assetid"].to_i }
            .map do |row|
              released = row["lastreleased"].to_s[/\A[1-9]\d{3}-\d{2}-\d{2}/]
              historical ||= released.present? && released < cutoff
              {
                asset_id: row["assetid"].to_i,
                api_mod_id: row["modid"].to_i,
                payload: row,
                content_digest: CatalogEntry.digest_for(row),
                active: true,
                date_checked: historical,
                created_at: now,
                updated_at: now
              }
            end
        CatalogEntry.transaction do
          CatalogEntry.upsert_all(
            entries,
            unique_by: :asset_id,
            # Both timestamps are supplied above, including updates on conflicts.
            record_timestamps: false,
            update_only: %i[api_mod_id payload content_digest active updated_at]
          )
          CatalogEntry
            .where.not(asset_id: entries.map { |entry| entry[:asset_id] })
            .update_all(active: false)
        end
        Jobs.enqueue(:vsmod_catalog_dates)
      end
    end

    def self.refresh_dates
      DistributedMutex.synchronize(
        "vsmod:catalog-index",
        validity: 10.minutes
      ) do
        entries =
          CatalogEntry.available.where(date_checked: false).order(:id).limit(20)
        entries.each do |entry|
          detail = Api.new.detail(entry.api_mod_id)
          unless detail["assetid"].to_i == entry.asset_id
            raise Api::Error, "Project page mismatch"
          end
          published_at = Time.find_zone!("UTC").parse(detail["created"].to_s)
          raise Api::Error, "Missing project creation date" unless published_at
          entry.update!(published_at: published_at, date_checked: true)
        rescue Api::NotFound
          entry.update!(active: false)
        end
        if CatalogEntry.available.where(date_checked: false).exists?
          Jobs.enqueue(:vsmod_catalog_dates)
        else
          DailyDigest.schedule
        end
      end
    end
  end
end
