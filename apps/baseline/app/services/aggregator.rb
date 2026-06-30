# frozen_string_literal: true

module Bench
  module Services
    class Aggregator
      include Deps["services.a", "services.b", "services.c"]

        def call(n) = a.call(n) + b.call(n) + c.call(n)
    end
  end
end
