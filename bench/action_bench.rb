# frozen_string_literal: true

# Benchmarks a minimal Hanami::Action.
#
# Runs in its own process so we only load one gem version at a time. run.rb drives it and sets SIDE
# to "baseline" or "candidate" (see config.rb).
#
#   SIDE=baseline ruby bench/action_bench.rb
#   SIDE=candidate ruby bench/action_bench.rb
#
# Prints one JSON line starting with "RESULT:" on stdout. Everything else (bundler noise,
# benchmark-ips tables) goes to stderr, so the runner can parse the result cleanly.

require "json"
require_relative "../config"

SIDE = BenchConfig.side(ENV.fetch("SIDE", "candidate"))
ACTION_GEM, ACTION_REQ = SIDE.fetch(:action_gem)

# Send bundler/inline's noise to stderr.
$stdout.sync = true
real_stdout = $stdout
$stdout = $stderr

require "bundler/inline"
gemfile do
  source "https://rubygems.org"
  gem ACTION_GEM, ACTION_REQ # provides Hanami::Action
  gem "rack"
  gem "benchmark-ips"
end

require "hanami/action"
require "rack"
require "benchmark/ips"

GEM_VERSION = Gem.loaded_specs[ACTION_GEM].version.to_s

# The "minimal action" from the announcement: it just sets a body.
class BenchAction < Hanami::Action
  def handle(request, response)
    response.body = "Hello, World!"
  end
end

# Built once. In 3.0 the frozen config is set up here, so what we time below is just the per-request
# work. That's fair to 2.3, which pays its config cost on every call no matter what.
action = BenchAction.new
env = Rack::MockRequest.env_for("/")

# Exact object count for one call, with no GC noise.
def allocations
  GC.start
  GC.disable
  before = GC.stat(:total_allocated_objects)
  yield
  GC.stat(:total_allocated_objects) - before
ensure
  GC.enable
end

# Warm up caches, autoloads, frozen-string dedup, and so on.
50_000.times { action.call(env) }

# Check the action really does respond 200.
status, _headers, body = action.call(env)
rendered = body.respond_to?(:each) ? body.to_enum(:each).to_a.join : body.to_s
raise "unexpected status #{status}" unless status == 200

# Allocations for a single call. We take the smallest of a few samples to drop any one-off lazy
# setup that slipped past the warmup.
alloc_samples = Array.new(20) { allocations { action.call(env) } }
alloc = alloc_samples.min

# Throughput.
report = Benchmark.ips do |x|
  x.config(time: 5, warmup: 2)
  x.report("#{SIDE[:label]} minimal action") { action.call(env) }
end
ips = report.entries.first.ips

$stdout = real_stdout
puts "RESULT:" + JSON.generate(
  benchmark: "action",
  side: SIDE[:key],
  label: SIDE[:label],
  gem_version: GEM_VERSION,
  ruby: RUBY_DESCRIPTION,
  allocations: alloc,
  alloc_samples: alloc_samples,
  ips: ips,
  body: rendered
)
