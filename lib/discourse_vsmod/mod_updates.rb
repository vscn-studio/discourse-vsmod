# frozen_string_literal: true

module ::DiscourseVsmod
  class ModUpdates
    def self.record(project, previous_snapshot, snapshot)
      previous_ids =
        Array(previous_snapshot["releases"]).map do |release|
          release["release_id"]
        end
      releases =
        Array(snapshot["releases"]).reject do |release|
          !release["release_id"].to_i.positive? ||
            previous_ids.include?(release["release_id"])
        end
      return if releases.empty?
      key =
        "update:#{project.asset_id}:#{Digest::SHA256.hexdigest(releases.map { |release| release["release_id"] }.sort.join(","))}"
      notes =
        releases.map do |release|
          {
            "label" => [
              release["identifier"] || release["filename"],
              release["version"]
            ].compact_blank.join(" "),
            "game_versions" => release["game_versions_text"],
            "excerpt" => changelog_excerpt(release["changelog_cooked"])
          }
        end
      Subscription
        .where(project_id: project.id, level: [2, 3])
        .find_each do |subscription|
          # A newly selected level only applies to subsequently discovered releases.
          Delivery.create_or_find_by!(
            user_id: subscription.user_id,
            event_key: key
          ) do |delivery|
            delivery.project_id = project.id
            delivery.payload = {
              "kind" => "update",
              "email" => subscription.level == 3,
              "name" => snapshot["name"],
              "author" => snapshot["author"],
              "release_notes" => notes,
              "tags" => snapshot["tags"]
            }
          end
        end
    end

    def self.changelog_excerpt(cooked)
      fragment = Nokogiri::HTML5.fragment(cooked.to_s)
      fragment.css("br").each { |node| node.replace("\n") }
      fragment
        .css("p, li, div, h1, h2, h3, h4, h5, h6, tr, pre")
        .each { |node| node.add_next_sibling("\n") }
      fragment.css("td, th").each { |node| node.add_next_sibling(" ") }
      fragment.text.lines.map(&:squish).compact_blank.join("\n").truncate(1000)
    end

    def self.visible?(project, guardian)
      topic = project&.topic
      post = topic&.first_post
      project&.source_available && topic && post && topic.visible? &&
        !post.hidden? && !post.trashed? && guardian.can_see?(topic)
    end
  end
end
