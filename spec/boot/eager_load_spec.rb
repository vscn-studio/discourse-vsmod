# frozen_string_literal: true

require "rspec"
require "open3"
require "rbconfig"

# The engine is loaded only in the child process to preserve boot order.
RSpec.describe "Plugin eager loading" do # rubocop:disable RSpec/DescribeClass
  it "activates before models load and loads controller exception handlers before after_initialize" do
    output, errors, status =
      Open3.capture3(
        { "RAILS_ENV" => "production" },
        RbConfig.ruby,
        File.expand_path("../support/eager_load.rb", __dir__)
      )

    expect(status.success?).to eq(true), errors
    expect(output).to include(
      "Plugin activation completed before Discourse models were available"
    )
    expect(output).to include(
      "Rails eager loading completed before plugin after_initialize"
    )
  end
end
