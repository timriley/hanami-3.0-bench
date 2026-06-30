# frozen_string_literal: true

# Full-stack per-request benchmark. Boots a real Hanami app and runs a request through the whole
# rack stack: router -> action -> injected component graph -> view render -> response.
#
# Run from inside an app dir, e.g.:
#   cd apps/candidate && REQ_PATH=/work bundle exec ruby ../../bench/fullstack_bench.rb
#
# Prints one "RESULT:" JSON line on stdout; everything else goes to stderr.

require "json"
require_relative "../config"

NS = ENV.fetch("NS", BenchConfig::APP_NAMESPACE)
REQUEST_PATH = ENV.fetch("REQ_PATH", "/work")
ENV["HANAMI_ENV"] = "production"
# Quiet the per-request logger so it doesn't dominate timing.
ENV["HANAMI_LOG_LEVEL"] = "fatal"

$stdout.sync = true
real_stdout = $stdout
$stdout = $stderr

require File.join(Dir.pwd, "config", "app")
app_class = Object.const_get("#{NS}::App")
app_class.boot

require "rack/mock_request"
require "benchmark/ips"

app = Hanami.app
env = Rack::MockRequest.env_for(REQUEST_PATH)

def allocations
  GC.start
  GC.disable
  before = GC.stat(:total_allocated_objects)
  yield
  GC.stat(:total_allocated_objects) - before
ensure
  GC.enable
end

# Sanity check.
status, _headers, body = app.call(env)
rendered = body.respond_to?(:each) ? body.to_enum(:each).to_a.join : body.to_s
raise "expected 200, got #{status}: #{rendered[0, 200]}" unless status == 200

# Warm up.
30_000.times { app.call(env) }

alloc_samples = Array.new(20) { allocations { app.call(env) } }
alloc = alloc_samples.min

report = Benchmark.ips do |x|
  x.config(time: 5, warmup: 2)
  x.report("#{NS} #{REQUEST_PATH}") { app.call(env) }
end
ips = report.entries.first.ips

hanami_version = Gem.loaded_specs["hanami"].version.to_s

$stdout = real_stdout
puts "RESULT:" + JSON.generate(
  benchmark: "fullstack",
  namespace: NS,
  path: REQUEST_PATH,
  hanami_version: hanami_version,
  ruby: RUBY_DESCRIPTION,
  allocations: alloc,
  alloc_samples: alloc_samples,
  ips: ips,
  body_len: rendered.length
)
