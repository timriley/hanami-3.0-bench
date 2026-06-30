# frozen_string_literal: true

# Runs the full-stack in-process benchmark across both apps and prints a comparison. Each app boots
# in its own subprocess under its own bundle. Writes results/fullstack.json.
#
#   ruby bench/fullstack_run.rb
#   TRIALS=5 ruby bench/fullstack_run.rb

require "json"
require "open3"
require_relative "../config"

TRIALS = Integer(ENV.fetch("TRIALS", "3"))
REQ_PATH = ENV.fetch("REQ_PATH", "/work")
SIDES = BenchConfig.sides
WORKER = File.join(__dir__, "fullstack_bench.rb")

def run_one(side)
  dir = BenchConfig.app_path(side)
  env = {
    "NS" => BenchConfig::APP_NAMESPACE,
    "REQ_PATH" => REQ_PATH,
    "BUNDLE_GEMFILE" => File.join(dir, "Gemfile")
  }
  out, _err, status = Open3.capture3(
    env, "bundle", "exec", "ruby", File.join(__dir__, "fullstack_bench.rb"),
    chdir: dir
  )
  raise "subprocess failed for #{side[:label]}" unless status.success?

  line = out.lines.find { |l| l.start_with?("RESULT:") }
  raise "no RESULT for #{side[:label]}" unless line

  JSON.parse(line.sub("RESULT:", ""), symbolize_names: true)
end

results = {}
SIDES.each do |side|
  ips = []
  allocs = []
  version = nil
  TRIALS.times do |i|
    $stderr.print "\rrunning fullstack #{side[:label]} trial #{i + 1}/#{TRIALS}   "
    data = run_one(side)
    ips << data[:ips]
    allocs << data[:allocations]
    version = data[:hanami_version]
  end
  results[side[:key]] = {
    label: side[:label],
    hanami_version: version,
    allocations: allocs.min,
    ips_median: ips.sort[ips.size / 2],
    ips_all: ips
  }
end
$stderr.print "\r#{' ' * 50}\r"

def fmt(n) = n.round.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\1,').reverse

base_key, cand_key = BenchConfig::ORDER
a = results[base_key]
b = results[cand_key]

puts
puts "Full-stack request: #{REQ_PATH} (router -> action -> DI graph -> view render)"
puts "Ruby: #{RUBY_DESCRIPTION}"
puts "Trials per cell: #{TRIALS} (throughput = median i/s; allocations = exact per request)"
puts
printf("%-14s %14s %14s %12s\n", "", "#{a[:label]} (#{a[:hanami_version]})", "#{b[:label]} (#{b[:hanami_version]})", "change")
printf("%-14s %14s %14s %12s\n",
  "allocations", a[:allocations], b[:allocations],
  "#{(a[:allocations].to_f / b[:allocations]).round(1)}x fewer")
printf("%-14s %14s %14s %12s\n",
  "throughput", fmt(a[:ips_median]), fmt(b[:ips_median]),
  "#{(b[:ips_median] / a[:ips_median]).round(2)}x")
puts

File.write(
  File.join(BenchConfig::ROOT, "results", "fullstack.json"),
  JSON.pretty_generate(results)
)
puts "(full results written to results/fullstack.json)"
