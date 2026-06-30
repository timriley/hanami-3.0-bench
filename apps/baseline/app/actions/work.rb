# frozen_string_literal: true

module Bench
  module Actions
    class Work < Bench::Action
      include Deps["services.aggregator", "views.report"]

      def handle(request, response)
        total = aggregator.call(10)
        response.body = report.call(total: total, items: %w[one two three]).to_s
      end
    end
  end
end
