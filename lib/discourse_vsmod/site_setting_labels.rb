# frozen_string_literal: true

module ::DiscourseVsmod
  module SiteSettingLabels
    def humanized_names(setting)
      return super unless setting.to_s.start_with?("vsmod_")

      I18n.t("vsmod.settings.#{setting}")
    end
  end
end
