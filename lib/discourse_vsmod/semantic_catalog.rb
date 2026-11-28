# frozen_string_literal: true

module ::DiscourseVsmod
  class SemanticCatalog
    def self.enabled?
      defined?(::DiscourseAi::Embeddings::SemanticSearch) &&
        SiteSetting.discourse_ai_enabled &&
        SiteSetting.ai_embeddings_semantic_search_enabled &&
        ::DiscourseAi::Embeddings.enabled?
    end

    def self.model_key(definition)
      Digest::SHA256.hexdigest(
        [
          definition.id,
          definition.updated_at.utc.iso8601(6),
          definition.dimensions,
          definition.embed_prompt,
          definition.search_prompt
        ].join(":")
      )
    end

    def self.index_batch
      return unless enabled?
      vector = ::DiscourseAi::Embeddings::Vector.instance
      key = model_key(vector.vdef)
      CatalogEntry
        .available
        .select(:id, :payload, :content_digest)
        .where(
          "embedding_key IS DISTINCT FROM ? OR embedding_digest IS DISTINCT FROM content_digest",
          key
        )
        .order(:id)
        .limit(SiteSetting.vsmod_embedding_batch_size)
        .each do |entry|
          text = CatalogEntry.search_text(entry.payload)
          text = [vector.vdef.embed_prompt.presence, text].compact.join(" ")
          embedding = vector.vector_from(text)
          validate_vector!(embedding, vector.vdef.dimensions)
          # A concurrent catalog refresh must leave the newer content pending.
          entry.update!(
            embedding: embedding,
            embedding_key: key,
            embedding_digest: entry.content_digest
          )
        end
    end

    def self.validate_vector!(vector, dimensions)
      unless vector.is_a?(Array) && vector.size == dimensions &&
               vector.all? { |value| value.is_a?(Numeric) && value.finite? } &&
               vector.any? { |value| value != 0 }
        raise Api::Error, "Invalid AI embedding"
      end
    end

    def self.search(query, category: "mods")
      raise Discourse::InvalidAccess unless enabled?
      query = query.to_s.strip[0, 200]
      if query.size < SiteSetting.min_search_term_length
        raise Discourse::InvalidParameters.new(:q)
      end
      vector = ::DiscourseAi::Embeddings::Vector.instance
      key = model_key(vector.vdef)
      embedding =
        Discourse
          .cache
          .fetch(
            "vsmod:query:#{key}:#{Digest::SHA256.hexdigest(query)}",
            expires_in: 1.week
          ) do
            values = vector.vector_from(query, true)
            validate_vector!(values, vector.vdef.dimensions)
            values
          end
      # Discourse AI installs pgvector. PostgreSQL arrays keep migrations independent of AI.
      operator = vector.vdef.pg_function == "<#>" ? "<#>" : "<=>"
      distance =
        CatalogEntry.sanitize_sql_array(
          ["(embedding::vector #{operator} ?::vector)", embedding.to_json]
        )
      catalog = CatalogCategory.filter(CatalogEntry.available, category)
      entries =
        catalog.where(embedding_key: key).where(
          "embedding_digest = content_digest"
        )
      total = catalog.count
      indexed = entries.count
      items =
        entries.order(Arel.sql(distance), :asset_id).limit(100).pluck(:payload)
      {
        items: items,
        indexed: indexed,
        catalog_total: total,
        indexing: indexed < total || CatalogEntry.available.empty?
      }
    end
  end
end
