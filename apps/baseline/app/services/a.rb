# frozen_string_literal: true

module Bench
  module Services
    class A
      include Deps["services.d", "services.e"]

        def call(n) = d.call(n) + e.call(n)
    end
  end
end
