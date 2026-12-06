# frozen_string_literal: true

require "digest"

module ::DiscourseVsmod
  class Content
    COOK_OPTIONS = { features: { "text-post-process" => false } }.freeze
    COUNTERS = %w[downloads follows comments trendingpoints].freeze
    EXTERNAL_LINKS = %w[
      homepageurl
      sourcecodeurl
      issuetrackerurl
      wikiurl
      trailervideourl
    ].freeze

    # Keep mentions inert in stored Markdown, including when core recooks it
    # without the importer's options. Comments separate the mention tokens while
    # preserving visible text; link destinations and code are left intact.
    def self.without_mentions(text)
      text.gsub(/(?<![\p{L}\p{M}\p{N}])@(?=[\p{L}\p{M}\p{N}_])/, "@<!-- -->")
    end

    class UpstreamMarkdown < ::HtmlToMarkdown
      private

      (1..6).each do |level|
        define_method("visit_h#{level}") { |node| "\n\n#{super(node)}\n\n" }
      end

      def visit_text(node)
        text = super
        return text if node.ancestors("code, pre, tt").present?
        # Decoded text must not introduce new HTML, such as span.mention.
        text =
          text.gsub("<", "&lt;").gsub(">", "&gt;") unless @within_html_block
        Content.without_mentions(text)
      end
    end

    def self.safe_url(value)
      return if value.blank? || value.to_s.match?(/[\x00-\x20]/)
      uri = URI.parse(value.to_s)
      if %w[http https].include?(uri.scheme) && uri.host.present? &&
           uri.userinfo.nil?
        uri.to_s
      end
    rescue URI::InvalidURIError
      nil
    end

    def self.download_url(value, file_id: nil, filename: nil)
      url = safe_url(value)
      return unless url

      target = cdn_origin
      return url unless target

      source = URI.parse(url)
      unless source.host == "mods.vintagestory.at" &&
               source.path.match?(%r{\A/download/[1-9]\d*(?:/|\z)})
        # The API's mainfile is a storage URL. The proxy serves the official
        # download route, which takes a file ID, distinct from the release ID.
        unless %w[mods.vintagestory.at moddbcdn.vintagestory.at].include?(
                 source.host
               ) && file_id.to_s.match?(/\A[1-9]\d*\z/)
          return url
        end
        path = "/download/#{file_id}"
        path += "/#{ERB::Util.url_encode(filename)}" if filename.present?
        source = URI.parse("https://mods.vintagestory.at#{path}")
      end
      target.path = source.path
      target.query = source.query
      target.fragment = source.fragment
      target.to_s
    rescue URI::InvalidURIError, ArgumentError
      url
    end

    def self.cdn_origin
      value = SiteSetting.vsmod_download_cdn_host.to_s.strip
      return if value.blank?
      value = "https://#{value}" if value.exclude?("://")
      url = safe_url(value)
      return unless url
      uri = URI.parse(url)
      return unless valid_cdn_host?(uri.host)
      return if ["", "/"].exclude?(uri.path) || uri.query || uri.fragment
      return unless uri.port.between?(1, 65_535)
      uri
    rescue URI::InvalidURIError, ArgumentError
      nil
    end

    # Rewrite at serialization time so settings apply to existing snapshots.
    # Copy each release to keep persisted upstream URLs and digests stable.
    def self.for_display(snapshot)
      snapshot.merge(
        "releases" =>
          Array(snapshot["releases"]).map do |release|
            displayed =
              release.merge(
                "download_url" =>
                  download_url(
                    release["download_url"],
                    file_id: release["file_id"],
                    filename: release["filename"]
                  )
              )
            if displayed["download_url"] != release["download_url"]
              displayed["upstream_download_url"] = safe_url(
                release["download_url"]
              )
            end
            displayed
          end
      )
    end

    def self.valid_cdn_host?(value)
      return false if value.length > 253 || value.end_with?(".")

      labels = value.split(".")
      return false if labels.any? { |label| label.length > 63 }

      labels.all? do |label|
        label.match?(/\A[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?\z/)
      end
    end

    def self.install_url(identifier, version)
      return unless identifier.to_s.match?(/\A[a-zA-Z0-9][a-zA-Z0-9_.-]*\z/)
      unless version.to_s.match?(
               /\A\d+\.\d+\.\d+(?:-[a-zA-Z0-9.-]+)?(?:\+[a-zA-Z0-9.-]+)?\z/
             )
        return
      end
      "vintagestorymodinstall://#{identifier}@#{version}"
    end

    def initialize(data)
      raise Api::Error, "Invalid project detail" unless data.is_a?(Hash)
      %w[releases screenshots tags modidstrs].each do |key|
        unless data[key].nil? || data[key].is_a?(Array)
          raise Api::Error, "Invalid project #{key}"
        end
      end
      %w[releases screenshots].each do |key|
        unless Array(data[key]).all? { |row| row.is_a?(Hash) }
          raise Api::Error, "Invalid project #{key}"
        end
      end
      @data = data
    end

    def snapshot
      @snapshot ||=
        begin
          description = markdown(@data["text"])
          identifiers =
            (
              Array(@data["modidstrs"]) +
                Array(@data["releases"]).map { |release| release["modidstr"] }
            ).compact.map(&:to_s).reject(&:blank?).uniq.sort
          {
            "asset_id" => @data.fetch("assetid").to_i,
            "api_mod_id" => @data.fetch("modid").to_i,
            "name" => @data["name"].to_s,
            "author" => @data["author"].to_s,
            "side" => @data["side"],
            "type" => @data["type"],
            "identifiers" => identifiers,
            "identifiers_text" => identifiers.join(", "),
            "tags" => Array(@data["tags"]).map(&:to_s),
            "logo" =>
              self.class.safe_url(@data["logofile"] || @data["logofiledb"]),
            "official_url" =>
              "https://mods.vintagestory.at/show/mod/#{@data.fetch("assetid").to_i}",
            "description_markdown" => description,
            "description_cooked" => PrettyText.cook(description, COOK_OPTIONS),
            "external_links" =>
              EXTERNAL_LINKS.filter_map do |key|
                (url = self.class.safe_url(@data[key])) &&
                  { "kind" => key, "url" => url }
              end,
            "screenshots" =>
              Array(@data["screenshots"]).filter_map do |image|
                self.class.safe_url(image["mainfile"])
              end,
            "releases" => releases,
            "downloads" => @data["downloads"].to_i,
            "follows" => @data["follows"].to_i,
            "comments" => @data["comments"].to_i
          }
        end
    end

    def digest
      Digest::SHA256.hexdigest(
        [SiteSetting.default_locale, without_counters(snapshot)].to_json
      )
    end

    def title
      suffix = translate("topic_title_suffix", page_id: snapshot["asset_id"])
      name =
        snapshot["name"].gsub(/[\r\n]/, " ").strip.presence ||
          translate("untitled_project")
      limit = SiteSetting.max_topic_title_length
      budget = [limit - suffix.length, 1].max
      "#{name.truncate(budget, omission: "…")}#{suffix}".truncate(
        limit,
        omission: "…"
      )
    end

    def raw
      s = snapshot
      footer = "\n\n[#{translate("original")}](#{s["official_url"]})\n"
      max_length = SiteSetting.max_post_length - 20
      header = "#{translate("author_line", author: escape(s["author"]))}\n\n"
      header << "#{s["tags"].map { |tag| escape(tag) }.join(" · ")}\n\n"
      header = header.truncate([max_length / 5, 600].min, separator: "\n\n")
      if s["logo"] && s["logo"].length < 500
        header << "![#{escape(s["name"].truncate(100))}](<#{s["logo"]}>)\n\n"
      end
      description = s["description_markdown"]
      marker =
        "[#{translate("description")}](#{s["official_url"]}#vsmod-description)"
      budget = max_length - header.length - footer.length - marker.length - 2
      if description.length > budget
        marker = marker.sub(/\)\z/, "-excerpt)")
        description =
          description.truncate(
            [budget - "-excerpt".length, 1].max,
            omission: "…"
          )
      end
      body = "#{header}#{marker}\n\n#{description}"
      limit = max_length
      if defined?(::DiscourseAi::Translation) &&
           SiteSetting.respond_to?(:ai_translation_max_post_length) &&
           SiteSetting.ai_translation_enabled
        limit = [limit, SiteSetting.ai_translation_max_post_length].min
      end
      body + changelog_blocks(limit - body.length - footer.length) + footer
    end

    private

    def changelog_blocks(budget)
      blocks = +""
      return blocks if budget <= 0
      snapshot["releases"].each do |release|
        text = release["changelog_markdown"]
        next if text.blank? || text.length > budget - blocks.length
        label =
          escape(
            "#{translate("changelog")} · #{release["identifier"]} #{release["version"]}"
          )
        marker =
          "[#{label}](#{snapshot["official_url"]}#vsmod-changelog-#{release["release_id"]})"
        # Quote each block to preserve its boundaries through native AI translation.
        block =
          "\n\n> #{marker}\n>\n" +
            text.lines.map { |line| "> #{line.chomp}\n" }.join
        next if block.length > budget - blocks.length
        blocks << block
      end
      blocks
    end

    def translate(key, **options)
      I18n.t("vsmod.#{key}", **options, locale: SiteSetting.default_locale)
    end

    def releases
      Array(@data["releases"])
        .map do |release|
          changelog = markdown(release["changelog"])
          {
            "release_id" => release["releaseid"].to_i,
            "file_id" => release["fileid"].to_i,
            "identifier" => release["modidstr"].presence,
            "version" => release["modversion"].to_s,
            "prerelease" =>
              release["modversion"].to_s.match?(/\A\d+\.\d+\.\d+-/),
            "filename" => release["filename"].to_s,
            "download_url" => self.class.safe_url(release["mainfile"]),
            "install_url" =>
              self.class.install_url(
                release["modidstr"],
                release["modversion"]
              ),
            "game_versions" =>
              Array(release["tags"]).map(&:to_s).reject(&:blank?),
            "game_versions_text" =>
              Array(release["tags"]).map(&:to_s).reject(&:blank?).join(", "),
            "created" => release["created"].to_s,
            "downloads" => release["downloads"].to_i,
            "changelog_cooked" => PrettyText.cook(changelog, COOK_OPTIONS),
            "changelog_markdown" => changelog
          }
        end
        .sort_by { |release| [release["created"], release["release_id"]] }
        .reverse
    end

    def markdown(html)
      fragment = Nokogiri::HTML5.fragment(html.to_s)
      # HtmlToMarkdown drops unsupported elements together with their children.
      fragment
        .css(
          "section, article, main, header, footer, figure, figcaption, details, summary"
        )
        .each { |node| node.name = "div" }
      # The ModDB editor also uses pre for rich prose with inline links.
      # Keep plain preformatted samples and explicitly marked code intact.
      fragment
        .css("pre")
        .each do |node|
          if node.at_css("a[href]") && !node.at_css("code, tt") &&
               !node["class"].to_s.match?(
                 /(?:lang(?:uage)?-|highlight|prettyprint)/i
               )
            node.name = "p"
          end
        end
      fragment
        .css(".spoiler > .spoiler-toggle")
        .each { |node| node.name = "h3" }
      fragment
        .css("a[href], img[src]")
        .each do |node|
          attribute = node.name == "a" ? "href" : "src"
          begin
            absolute =
              URI.join("https://mods.vintagestory.at/", node[attribute]).to_s
            safe = self.class.safe_url(absolute)
            safe ? node[attribute] = safe : node.remove_attribute(attribute)
          rescue URI::InvalidURIError
            node.remove_attribute(attribute)
          end
        end
      UpstreamMarkdown.new(fragment.to_html).to_markdown
    end

    def escape(text)
      escaped =
        text.to_s.gsub(/([\\`*_{}\[\]()#+!|>])/, '\\\1').gsub(/[\r\n]/, " ")
      self.class.without_mentions(escaped.gsub("<", "&lt;"))
    end

    def without_counters(value)
      case value
      when Hash
        value
          .keys
          .sort
          .each_with_object({}) do |key, result|
            next if COUNTERS.include?(key)
            result[key] = without_counters(value[key])
          end
      when Array
        value.map { |item| without_counters(item) }
      else
        value
      end
    end
  end
end
