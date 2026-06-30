# Roadmap

This harness is deliberately small. Below are ideas for making it more solid,
more portable, and easier to trust, roughly in priority order. None of them
block using the repo today; they're just the next things worth doing.

## Reproducibility and trust

- **CI smoke test.** A GitHub Actions workflow (Ubuntu plus `apache2-utils` for
  `ab`) that runs `bin/bench --quick` on every push, so the harness doesn't rot
  as Hanami or Ruby move. It only needs to check that the runners produce results
  and the ordering holds (3.0 allocates less and runs faster). It doesn't need to
  police the exact numbers, which depend on the machine.
- **Pin the toolchain harder.** `.ruby-version` covers Ruby. We could also commit
  a top-level `Gemfile.lock` for the harness gems and record the exact `ab` and
  Puma versions used for a published run.
- **Repeat the HTTP runs.** The `ab` benchmarks are single-shot today. Running
  each a few times and reporting the median and spread would make the p99 numbers
  more trustworthy, since those are the noisiest figures we quote.
- **Save run metadata with the results.** Each `results/*.json` could include the
  Ruby version, OS, arch, CPU, and a timestamp, so a snapshot describes itself
  instead of relying on the README.

## Portability

- **Try it on Linux.** All numbers so far are Apple Silicon. Check that the story
  holds on x86-64 Linux and note any differences. Allocation counts should be
  stable; throughput ratios may shift.
- **Support `wrk` or `oha` as well as `ab`.** ApacheBench is everywhere but old.
  Supporting a modern load generator (and picking whichever is installed) would
  improve the HTTP numbers and drop the macOS `/usr/sbin/ab`-on-PATH gotcha.
- **A container image.** A Dockerfile or Compose setup with Ruby and `ab` baked
  in would let people run the whole thing with one command on comparable
  hardware.

## Coverage

- **Vary the graph size.** The full-stack win scales with how much the container
  does per request. A flag to scaffold a shallow, medium, or deep graph would
  show the whole curve instead of one point, and make the "it depends on your
  app" caveat concrete.
- **A DB-bound endpoint.** Everything here is `--skip-db` on purpose. An optional
  endpoint that does some (fake) IO would show how the framework savings turn
  into spare CPU and memory once real work takes over.
- **Measure memory, not just allocations.** We count allocations, which is a
  clean, exact signal. Measuring RSS or retained heap under load would speak to
  the "fraction of the memory" claim in real terms.
- **More micro-benchmarks.** Router dispatch and params parsing are hot paths
  worth isolating the same way we do the action and view.

## Ergonomics

- **`--format=json|markdown` output** from `bin/bench`, so people can paste a
  result table straight into an issue or PR.
- **Trim the generated apps (optional).** They're stock `hanami new` output, so
  they include `spec/`, `Guardfile`, and other things the benchmark never
  touches. Keeping them makes the apps "real"; trimming them would make the diff
  between the two apps easier to eyeball. Fine either way.
- **A single "story" command** that runs the full-stack suites and prints the
  announcement-shaped summary (allocations, throughput, tail latency) in one
  block.

## Maintenance

- **Write down the bump-to-final flow.** When a release goes from `rc` to final,
  it's a one-line edit in `config.rb` plus `bin/new-comparison` (or just bumping
  the apps' Gemfiles). Worth a short note so the next person doesn't have to work
  it out again.
- **Test `bin/new-comparison` end to end.** It's the least-exercised script,
  since it shells out to `hanami new` over the network. A dry-run mode and a
  manual test before the next bump would catch any CLI-flag changes between
  Hanami versions.
