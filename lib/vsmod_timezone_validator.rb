# frozen_string_literal: true

class VsmodTimezoneValidator
  def initialize(opts = {})
  end

  def valid_value?(value)
    Time.find_zone(value).present?
  end

  def error_message
    I18n.t("vsmod.invalid_timezone")
  end
end
