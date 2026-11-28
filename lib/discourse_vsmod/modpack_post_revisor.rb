# frozen_string_literal: true

module ::DiscourseVsmod
  module ModpackPostRevisor
    def revise!(editor, fields, opts = {}, &block)
      # PostsController includes every permitted plugin field even when omitted.
      # A missing manifest must not trigger a topic revision on ordinary edits.
      fields = fields.except(:vsmod_manifest, "vsmod_manifest") if fields[
        :vsmod_manifest
      ].blank? && fields["vsmod_manifest"].blank?
      super(editor, fields, opts, &block)
    end
  end
end
