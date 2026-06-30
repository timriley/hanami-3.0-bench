# frozen_string_literal: true

module Bench
  module Services
    class B
      include Deps["services.e", "services.f"]

        def call(n) = e.call(n) + f.call(n)
    end
  end
end
