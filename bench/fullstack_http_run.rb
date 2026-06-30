# frozen_string_literal: true

# Real HTTP throughput for the full-stack /work request. Boots each app's own config.ru under Puma
# (single worker, threaded) and drives it with ab. Writes results/fullstack-http.json.
#
#   ruby bench/fullstack_http_run.rb
#   REQUESTS=30000 CONCURRENCY=20 ruby bench/fullstack_http_run.rb

require "socket"
require "json"
require_relative "../config"

REQUESTS = ENV.fetch("REQUESTS", "20000")
CONCURRENCY = ENV.fetch("CONCURRENCY", "20")
REQ_PATH = ENV.fetch("REQ_PATH", "/work")
SIDES = BenchConfig.sides

def port_open?(port)
  Socket.tcp("127.0.0.1", port, connect_timeout: 0.2) { true }
rescue StandardError
  false
end

def wait_for(port, timeout: 40)
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
  until port_open?(port)
    return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    sleep 0.2
  end
  true
end

results = {}

SIDES.each do |side|
  dir = BenchConfig.app_path(side)
  port = side.fetch(:fullstack_http_port)
  log = "/tmp/fs_puma_#{side[:key]}.log"
  File.delete(log) if File.exist?(log)

  pid = spawn(
    {
      "BUNDLE_GEMFILE" => File.join(dir, "Gemfile"),
      "HANAMI_ENV" => "production",
      "HANAMI_LOG_LEVEL" => "fatal",
      "PORT" => port.to_s,
      "WEB_CONCURRENCY" => "0"
    },
    "bundle", "exec", "puma", "-e", "production",
    "-b", "tcp://127.0.0.1:#{port}",
    "-t", "8:8", File.join(dir, "config.ru"),
    chdir: dir, out: log, err: log
  )

  begin
    unless wait_for(port)
      warn "server #{side[:label]} never came up; log:"
      warn File.read(log)
      next
    end

    system("ab -n 3000 -c #{CONCURRENCY} http://127.0.0.1:#{port}#{REQ_PATH} > /dev/null 2>&1")
    ab = `ab -n #{REQUESTS} -c #{CONCURRENCY} http://127.0.0.1:#{port}#{REQ_PATH} 2>/dev/null`

    results[side[:key]] = {
      label: side[:label],
      rps: ab[/Requests per second:\s+([\d.]+)/, 1]&.to_f,
      p50_ms: ab[/50%\s+(\d+)/, 1]&.to_i,
      p99_ms: ab[/99%\s+(\d+)/, 1]&.to_i,
      failed: ab[/Failed requests:\s+(\d+)/, 1]&.to_i,
      non2xx: ab[/Non-2xx responses:\s+(\d+)/, 1]&.to_i || 0
    }
  ensure
    Process.kill("TERM", pid)
    Process.wait(pid)
  end
end

puts
puts "Full-stack HTTP, Puma (1 worker, 8 threads), ab -n #{REQUESTS} -c #{CONCURRENCY}, path #{REQ_PATH}"
puts
printf("%-8s %14s %10s %10s %10s %10s\n", "version", "req/s", "p50 ms", "p99 ms", "failed", "non-2xx")
SIDES.each do |side|
  r = results[side[:key]] or next
  printf("%-8s %14s %10s %10s %10s %10s\n",
    r[:label], r[:rps], r[:p50_ms], r[:p99_ms], r[:failed], r[:non2xx])
end

base_key, cand_key = BenchConfig::ORDER
if results[base_key] && results[cand_key]
  puts
  ratio = results[cand_key][:rps] / results[base_key][:rps]
  puts "#{results[cand_key][:label]} is #{ratio.round(2)}x the req/s of #{results[base_key][:label]}"
end

File.write(
  File.join(BenchConfig::ROOT, "results", "fullstack-http.json"),
  JSON.pretty_generate(results)
)
