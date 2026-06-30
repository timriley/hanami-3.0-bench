# frozen_string_literal: true

module Bench
  module Services
    class C
      include Deps["services.f", "services.g"]

        def call(n) = f.call(n) + g.call(n)
    end
  end
end
