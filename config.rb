# frozen_string_literal: true

# Everything about which versions we compare lives here.
#
# To benchmark a different pair of Hanami versions (say the next 3.x to 4.0 bump), this is the only
# file you edit: change the gem versions and regenerate the apps with `bin/new-comparison`. The
# workers, the runners, and the report all read from here.
#
# We compare two "sides", in this order: a `baseline` (the older version) and a `candidate` (the
# newer one). The directory names don't mention a version on purpose, so they don't need renaming
# between bumps. The version people see is `label`.

module BenchConfig
  ROOT = __dir__

  # Both apps share one namespace, so nothing else has to figure out which app is which. They boot
  # in separate subprocesses, so the shared constant never clashes.
  APP_NAMESPACE = "Bench"

  # Baseline is shown first (on the left) in every comparison.
  ORDER = %w[baseline candidate].freeze

  SIDES = {
    "baseline" => {
      label: "2.3",
      dir:   "apps/baseline",
      # The gem that provides Hanami::Action. It was renamed from hanami-controller to hanami-action
      # in 3.0, so each side names its own.
      action_gem: ["hanami-controller", "2.3.2"],
      view_gem:   ["hanami-view", "2.3.1"],
      # The umbrella gem and CLI, used only by bin/new-comparison to generate a fresh app for this
      # side.
      hanami_gem: ["hanami", "2.3.2"],
      cli_gem:    ["hanami-cli", "2.3.4"],
      new_flags:  %w[--skip-db --skip-assets],
      # Ports for the HTTP benchmarks. They have to differ between sides.
      micro_http_port:     9300,
      fullstack_http_port: 9310
    },
    "candidate" => {
      label: "3.0",
      dir:   "apps/candidate",
      action_gem: ["hanami-action", "3.0.0.rc1"],
      view_gem:   ["hanami-view", "3.0.0.rc1"],
      hanami_gem: ["hanami", "3.0.0.rc1"],
      cli_gem:    ["hanami-cli", "3.0.0.rc1"],
      new_flags:  %w[--skip-db --skip-assets --skip-mailer],
      micro_http_port:     9301,
      fullstack_http_port: 9311
    }
  }.freeze

  # The sides, in display order, each as a hash that also carries its own key.
  def self.sides
    ORDER.map { |key| side(key) }
  end

  def self.side(key)
    SIDES.fetch(key) { raise ArgumentError, "unknown side #{key.inspect}" }
            .merge(key: key)
  end

  # Absolute path to a side's generated app.
  def self.app_path(side)
    File.join(ROOT, side.fetch(:dir))
  end
end
