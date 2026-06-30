# frozen_string_literal: true

# Boots a minimal Hanami::Action under Puma. Run as a subprocess by http_run.rb.
#
#   SIDE=candidate PORT=9301 ruby bench/http_server.rb

require_relative "../config"

SIDE = BenchConfig.side(ENV.fetch("SIDE", "candidate"))
ACTION_GEM, ACTION_REQ = SIDE.fetch(:action_gem)
PORT = Integer(ENV.fetch("PORT", SIDE.fetch(:micro_http_port).to_s))

require "bundler/inline"
gemfile do
  source "https://rubygems.org"
  gem ACTION_GEM, ACTION_REQ
  gem "rack"
  gem "puma", "8.0.2"
end

require "hanami/action"
require "puma"
require "puma/configuration"
require "puma/launcher"

class BenchAction < Hanami::Action
  def handle(request, response)
    response.body = "Hello, World!"
  end
end

app = BenchAction.new

config = Puma::Configuration.new do |c|
  c.app app
  c.bind "tcp://127.0.0.1:#{PORT}"
  c.workers 0          # single process, threaded, so we isolate framework cost
  c.threads 8, 8
  c.log_requests false
  c.environment "production"
end

Puma::Launcher.new(config).run
