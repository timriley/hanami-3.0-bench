# frozen_string_literal: true

# Real HTTP throughput for the minimal action: boots each side's action under Puma and hits it with
# ApacheBench (ab). Writes results/micro-http.json.
#
#   ruby bench/http_run.rb
#   REQUESTS=100000 CONCURRENCY=20 ruby bench/http_run.rb

require "socket"
require "json"
require_relative "../config"

REQUESTS = ENV.fetch("REQUESTS", "50000")
CONCURRENCY = ENV.fetch("CONCURRENCY", "10")
SIDES = BenchConfig.sides

def port_open?(port)
  Socket.tcp("127.0.0.1", port, connect_timeout: 0.2) { true }
rescue StandardError
  false
end

def wait_for(port, timeout: 30)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
  until port_open?(port)
    return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    sleep 0.2
  end
  true
end

results = {}

SIDES.each do |side|
  port = side.fetch(:micro_http_port)
  log = "/tmp/puma_#{side[:key]}.log"
  pid = spawn(
    { "SIDE" => side[:key], "PORT" => port.to_s },
    "ruby", File.join(__dir__, "http_server.rb"),
    out: log, err: log
  )

  begin
    unless wait_for(port)
      warn "server #{side[:label]} never came up; log:"
      warn File.read(log)
      next
    end

    # Warm the server.
    system("ab -n 2000 -c #{CONCURRENCY} http://127.0.0.1:#{port}/ > /dev/null 2>&1")

    ab = `ab -n #{REQUESTS} -c #{CONCURRENCY} http://127.0.0.1:#{port}/ 2>/dev/null`
    results[side[:key]] = {
      label: side[:label],
      rps: ab[/Requests per second:\s+([\d.]+)/, 1]&.to_f,
      p50_ms: ab[/50%\s+(\d+)/, 1]&.to_i,
      p99_ms: ab[/99%\s+(\d+)/, 1]&.to_i,
      failed: ab[/Failed requests:\s+(\d+)/, 1]&.to_i
    }
  ensure
    Process.kill("TERM", pid)
    Process.wait(pid)
  end
end

puts
puts "HTTP throughput (minimal action), Puma (1 worker, 8 threads), ab -n #{REQUESTS} -c #{CONCURRENCY}"
puts
printf("%-12s %14s %10s %10s %10s\n", "version", "req/s", "p50 ms", "p99 ms", "failed")
SIDES.each do |side|
  r = results[side[:key]] or next
  printf("%-12s %14s %10s %10s %10s\n", r[:label], r[:rps], r[:p50_ms], r[:p99_ms], r[:failed])
end

base_key, cand_key = BenchConfig::ORDER
if results[base_key] && results[cand_key]
  puts
  ratio = results[cand_key][:rps] / results[base_key][:rps]
  puts "#{results[cand_key][:label]} is #{ratio.round(2)}x the req/s of #{results[base_key][:label]}"
end

File.write(
  File.join(BenchConfig::ROOT, "results", "micro-http.json"),
  JSON.pretty_generate(results)
)
