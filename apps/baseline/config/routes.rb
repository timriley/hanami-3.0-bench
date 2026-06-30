# frozen_string_literal: true

module Bench
  class Routes < Hanami::Routes
    get "/work", to: "work"
  end
end
