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
              "summary" =>
                releases
                  .map do |release|
                    Nokogiri::HTML5
                      .fragment(release["changelog_cooked"].to_s)
                      .text
                      .truncate(1000)
                  end
                  .join("\n\n"),
              "versions" =>
                releases
                  .map do |release|
                    [release["identifier"], release["version"]].compact.join(
                      " "
                    )
                  end
                  .join(", "),
              "tags" => snapshot["tags"]
            }
          end
        end
    end

    def self.visible?(project, guardian)
      topic = project&.topic
      post = topic&.first_post
      project&.source_available && topic && post && topic.visible? &&
        !post.hidden? && !post.trashed? && guardian.can_see?(topic)
    end
  end
end
