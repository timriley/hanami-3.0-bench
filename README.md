# Hanami performance benchmarks

> [!NOTE]
> This suite has been LLM-generated to help ascertain the performance improvements reported in the [Hanami 3.0 announcement]().

A small, self-contained harness for measuring the performance difference between two Hanami
versions. We built it to back up the "Faster by default" section of the Hanami 3.0 announcement with
real numbers, and set it up so you can run it yourself, or reuse it for the next version bump.

Out of the box it compares **Hanami 2.3 (baseline)** against **3.0 (candidate)**.

## What it measures

Two things, from least to most realistic:

1. **Micro-benchmarks.** A single minimal action and a single minimal view, on their own. These show
    the per-request framework cost, but they can't show component memoization, since there's only
    one component.
2. **Full-stack benchmarks.** Two real generated Hanami apps (`apps/baseline` and `apps/candidate`)
    with a realistic dependency graph: 9 services plus a view. A request runs through the whole
    stack (router, action, the injected component graph, view render, response). This is the
    headline, and it's where memoization shows up. In 2.3 the container rebuilds the whole graph on
    every request. In 3.0 it's memoized by default and built once.

Each one is measured two ways: in-process (just the framework cost) and over real HTTP (Puma plus
ApacheBench).

## Quick start

```sh
bin/setup     # check prerequisites, install the two app bundles
bin/bench     # run everything, print a combined report
```

For a quick first look:

```sh
bin/bench --quick          # 1 trial, fewer HTTP requests
bin/bench micro full       # just the named suites
bin/bench --help
```

Results print to the screen and also land in `results/*.json`.

### Prerequisites

- **Ruby.** See `.ruby-version` (4.0.5 when we captured these numbers). The two sides are only
  comparable on the same Ruby.
- **Bundler.** `gem install bundler` if you don't have it.
- **ApacheBench (`ab`).** Only the HTTP suites need it. Everything else runs without it, and
  `bin/bench` skips the HTTP suites if it's missing.

## Results (Ruby 4.0.5, arm64-darwin24, Apple Silicon)

This is one captured run. **Your absolute numbers will vary with hardware and Ruby version. The
ratios are what matter.** Run `bin/bench` to get your own (it overwrites `results/`).

**Micro-benchmarks**, in-process, framework cost only (median of 5 trials):

| benchmark | metric      | 2.3     | 3.0      | change     |
|-----------|-------------|---------|----------|------------|
| action    | allocations | 88      | 14       | 84% fewer  |
| action    | throughput  | 67.2k/s | 299.4k/s | 4.45x      |
| view      | allocations | 88      | 39       | 56% fewer  |
| view      | throughput  | 46.3k/s | 131.9k/s | 2.85x      |

**Micro-benchmark over HTTP** (hello-world action, Puma 1 worker / 8 threads):

| metric | 2.3   | 3.0    | change |
|--------|-------|--------|--------|
| req/s  | 9,412 | 11,437 | 1.22x  |

**Full-stack**, real apps with a component graph (the headline), in-process,
`/work` (median of 5 trials):

| metric      | 2.3     | 3.0      | change          |
|-------------|---------|----------|-----------------|
| allocations | 1,916   | 135      | **14.2x fewer** |
| throughput  | 2,795/s | 24,791/s | **8.87x**       |

**Full-stack over HTTP**, `/work` (Puma 1 worker / 8 threads, `ab -c 20`):

| metric | 2.3   | 3.0   | change    |
|--------|-------|-------|-----------|
| req/s  | 1,831 | 6,810 | **3.72x** |
| p50    | 11 ms | 3 ms  |           |
| p99    | 20 ms | 4 ms  |           |

The two apps render identical output. The only difference is the Hanami version and its memoization
default.

## How to read this

The gains are real, but **where you see them depends on what the request spends
its time on.**

- On its own, a 3.0 action does about **4.5x the work per second** of a 2.3 one and allocates **84%
  less**. The view is about **2.85x** and **56% less**.
- Over real HTTP with a trivial hello-world action, the server, TCP, and benchmark overhead swamp
  the action's own time, so req/s barely moves (about 1.2x). The win is there, it's just a tiny
  slice of a tiny request.
- A real app does much more framework work per request (routing, the component graph, params,
  rendering), so those small gains add up. The full-stack numbers are the headline: about **8.9x the
  requests/sec in-process and 3.6 to 3.7x over real HTTP**, allocating about **14x less**, with much
  tighter tail latency.
- The micro-benchmark's config caching is real, but **memoization is what actually moves the needle
  on a real app**, and a single-component micro-benchmark can't see it.

### A note on the HTTP numbers

The `ab` runs are single-shot, so treat them as ballpark. Across five runs on this machine, 2.3's
full-stack p99 sat around 15 to 25 ms and the throughput ratio around 3.6 to 3.7x, so they held
fairly steady here, but p99 in particular can jump around on a busier machine. The in-process
numbers (exact allocation counts, median of 5 trials) are steadier still, so lean on those for
precise claims. [ROADMAP.md](ROADMAP.md) has ideas for making the HTTP side more solid.

### Caveats and fairness

- The full-stack win scales with how much your container does per request. Our `/work` graph (9
  services plus a view) is meant to be non-trivial but not extreme. A thin app sees less, a big
  service graph more.
- 2.3 could memoize too, you just had to opt each component in. 3.0 makes it the **default**, which
  is why a stock app gets the win for free.
- The apps use `--skip-db` so the benchmark measures the framework, not a database. On a DB-bound
  endpoint the wall-clock is mostly queries, so the framework savings show up as spare CPU and
  memory rather than raw req/s.
- In-process throughput builds the action/view/app once, so 3.0's frozen config is set up at init
  and only the hot path is timed. That's fair to 2.3, which pays its config cost on every call no
  matter what.

## Reusing this for the next version bump

Everything about "which versions" lives in one file: **`config.rb`**. To compare a different pair
(say 3.0 vs 3.1, or 3.x vs 4.0):

1. Edit `config.rb`: set the `baseline` and `candidate` gem versions (and the `hanami`/`hanami-cli`
   versions used to generate the apps).
2. Regenerate the two apps: ```sh bin/new-comparison # generates apps/baseline + apps/candidate ```
   This generates a stock app with each side's `hanami-cli`, then scaffolds the same component graph
   into both. It won't overwrite existing apps unless you pass `--force`.
3. `bin/setup && bin/bench`.

The directory names (`baseline`/`candidate`) and the shared namespace (`Bench`) don't mention a
version on purpose, so nothing needs renaming between bumps. Only `config.rb` changes.

To rebuild just the component graph in an app you already have (without touching its Hanami
version), run the scaffolder directly:

```sh
ruby bench/scaffold_graph.rb apps/candidate
```

## Layout

```
config.rb                       the only file you edit to compare a new version pair
bin/
  setup                         check prerequisites, bundle install both apps
  bench                         the entrypoint: run suites, print a combined report
  new-comparison                regenerate the app pair for a new version bump
bench/
  run.rb                        in-process micro-benchmarks (action + view)
  http_run.rb                   micro HTTP throughput (Puma + ab)
  fullstack_run.rb              in-process full-stack /work
  fullstack_http_run.rb         full-stack HTTP throughput
  *_bench.rb / http_server.rb   single-version workers
  scaffold_graph.rb             generates the component graph into an app
  templates/show.html.erb       template for the view micro-benchmark
apps/
  baseline/                     generated app on the older Hanami (here 2.3)
  candidate/                    generated app on the newer Hanami (here 3.0)
results/                        captured *.json from the most recent run
```

## Methodology notes

- **Allocations.** Exact per-call object count from `GC.stat(:total_allocated_objects)`, with GC
  turned off around a single call, taken as the smallest of 20 samples after warmup (which drops any
  leftover lazy setup).
- **Throughput (in-process).** `benchmark-ips` over the hot path, median i/s across trials
  (`TRIALS`, default 3; the tables above use 5).
- **Throughput (HTTP).** `ab` against a real Puma server (1 worker, 8 threads), after a warm-up run.
- Each version loads in its own subprocess, so only one Hanami version is in memory at a time. The
  micro workers use `bundler/inline`; the full-stack apps use their own bundle.
