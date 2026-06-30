# frozen_string_literal: true

# Runs the in-process micro-benchmarks. Runs each side in its own subprocess (N trials), gathers the
# results, prints a comparison, and writes results/micro.json.
#
#   ruby bench/run.rb            # 3 trials of each by default
#   TRIALS=5 ruby bench/run.rb

require "json"
require "open3"
require_relative "../config"

TRIALS = Integer(ENV.fetch("TRIALS", "3"))
BENCHES = {
  "action" => "action_bench.rb",
  "view"   => "view_bench.rb"
}
SIDES = BenchConfig.sides

def run_one(script, side_key)
  out, _err, status = Open3.capture3(
    { "SIDE" => side_key },
    "ruby", File.join(__dir__, script)
  )
  raise "subprocess failed (#{side_key} #{script})" unless status.success?

  line = out.lines.find { |l| l.start_with?("RESULT:") }
  raise "no RESULT line from #{script} #{side_key}" unless line

  JSON.parse(line.sub("RESULT:", ""), symbolize_names: true)
end

results = {} # [bench][side_key] => {allocations:, ips:, gem_version:}

BENCHES.each do |bench, script|
  SIDES.each do |side|
    ips = []
    allocs = []
    gem_version = nil
    TRIALS.times do |i|
      $stderr.print "\rrunning #{bench} #{side[:label]} trial #{i + 1}/#{TRIALS}   "
      data = run_one(script, side[:key])
      ips << data[:ips]
      allocs << data[:allocations]
      gem_version = data[:gem_version]
    end
    (results[bench] ||= {})[side[:key]] = {
      label: side[:label],
      gem_version: gem_version,
      allocations: allocs.min,           # exact; min drops any residual lazy init
      ips_median: ips.sort[ips.size / 2],
      ips_all: ips
    }
  end
end
$stderr.print "\r#{' ' * 50}\r"

def fmt(n)
  n.round.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse
end

base_key, cand_key = BenchConfig::ORDER

puts
puts "Ruby: #{RUBY_DESCRIPTION}"
puts "Trials per cell: #{TRIALS} (throughput = median i/s; allocations = exact per call)"
puts

BENCHES.each_key do |bench|
  a = results[bench][base_key]
  b = results[bench][cand_key]

  puts "## #{bench.capitalize}  (hanami #{a[:gem_version]} -> #{b[:gem_version]})"
  puts
  printf("%-14s %14s %14s %10s\n", "", a[:label], b[:label], "change")
  printf("%-14s %14s %14s %10s\n",
    "allocations",
    a[:allocations], b[:allocations],
    "#{(100.0 * (a[:allocations] - b[:allocations]) / a[:allocations]).round}% fewer")
  printf("%-14s %14s %14s %10s\n",
    "throughput",
    fmt(a[:ips_median]), fmt(b[:ips_median]),
    "#{(b[:ips_median] / a[:ips_median]).round(2)}x")
  puts
end

File.write(
  File.join(BenchConfig::ROOT, "results", "micro.json"),
  JSON.pretty_generate(results)
)
puts "(full results written to results/micro.json)"
