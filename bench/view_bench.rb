# frozen_string_literal: true

# Benchmarks a minimal Hanami::View.
#
# run.rb drives it and sets SIDE to "baseline" or "candidate" (see config.rb).
#
#   SIDE=baseline ruby bench/view_bench.rb
#   SIDE=candidate ruby bench/view_bench.rb
#
# Prints one JSON line starting with "RESULT:" on stdout; everything else goes to stderr.
#
# Two view changes in 3.0 show up here:
#   1. The resolved config is frozen at init, out of the render hot path.
#   2. Exposures aren't wrapped in parts by default anymore.

require "json"
require_relative "../config"

SIDE = BenchConfig.side(ENV.fetch("SIDE", "candidate"))
VIEW_GEM, VIEW_REQ = SIDE.fetch(:view_gem)

$stdout.sync = true
real_stdout = $stdout
$stdout = $stderr

require "bundler/inline"
gemfile do
  source "https://rubygems.org"
  gem VIEW_GEM, VIEW_REQ
  gem "erubi"
  gem "benchmark-ips"
end

require "hanami/view"
require "benchmark/ips"

GEM_VERSION = Gem.loaded_specs[VIEW_GEM].version.to_s

class BenchView < Hanami::View
  config.paths = [File.join(__dir__, "templates")]
  config.template = "show"

  expose :name
  expose :items
end

view = BenchView.new
input = { name: "World", items: %w[one two three] }

def allocations
  GC.start
  GC.disable
  before = GC.stat(:total_allocated_objects)
  yield
  GC.stat(:total_allocated_objects) - before
ensure
  GC.enable
end

render = -> { view.call(**input).to_s }

# Warm up (template compilation happens on first render).
20_000.times { render.call }

rendered = render.call
raise "unexpected render: #{rendered.inspect}" unless rendered.include?("Hello, World")

alloc_samples = Array.new(20) { allocations { render.call } }
alloc = alloc_samples.min

report = Benchmark.ips do |x|
  x.config(time: 5, warmup: 2)
  x.report("#{SIDE[:label]} minimal view") { render.call }
end
ips = report.entries.first.ips

$stdout = real_stdout
puts "RESULT:" + JSON.generate(
  benchmark: "view",
  side: SIDE[:key],
  label: SIDE[:label],
  gem_version: GEM_VERSION,
  ruby: RUBY_DESCRIPTION,
  allocations: alloc,
  alloc_samples: alloc_samples,
  ips: ips
)
