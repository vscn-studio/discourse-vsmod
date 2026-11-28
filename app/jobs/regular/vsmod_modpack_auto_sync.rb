# frozen_string_literal: true

module ::Jobs
  class VsmodModpackAutoSync < ::Jobs::Base
    # Jobs queued before the API sync feature was removed may still run.
    def execute(_args)
    end
  end
end
