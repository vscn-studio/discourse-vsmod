# frozen_string_literal: true

module ::DiscourseVsmod
  module ModpackUploadReferences
    def on_custom_fields_change
      super
      return if !custom_fields_preloaded? && !custom_fields[Modpack::FIELD]
      TopicCustomField.transaction do
        field = _custom_fields.lock.find_by(name: Modpack::FIELD)
        ModpackResources.sync(field) if field
      end
    end
  end
end
