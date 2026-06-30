# frozen_string_literal: true

module Bench
  module Views
    class Report < Bench::View
      config.template = "report"

      expose :total
      expose :items
    end
  end
end
