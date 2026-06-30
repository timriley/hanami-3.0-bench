# frozen_string_literal: true

# Writes what the benchmark needs into a stock generated Hanami app:
#
#   * a component dependency graph (services a..h plus an aggregator),
#   * a "work" action that resolves the graph and renders a view (the full stack), and
#   * a route for /work.
#
# Both apps get byte-for-byte identical code, so the only thing that differs is the Hanami version.
# Run:
#
#   ruby bench/scaffold_graph.rb apps/candidate
#   ruby bench/scaffold_graph.rb apps/baseline
#
# The namespace defaults to BenchConfig::APP_NAMESPACE ("Bench"); pass a second argument to override
# it. The graph (arrows mean "depends on"):
#
#   aggregator -> a, b, c
#   a -> d, e        b -> e, f        c -> f, g
#   d -> h           e -> h
#   f, g, h -> (leaves)
#
# Without memoization the shared nodes (e, f, h) get rebuilt at every injection point, on every
# request. With memoization each is built once.

require_relative "../config"
require "fileutils"

app_arg = ARGV[0] or abort "usage: scaffold_graph.rb APP_DIR [NAMESPACE]"
ns = ARGV[1] || BenchConfig::APP_NAMESPACE

# APP_DIR may be absolute or relative to the repo root.
root = File.absolute_path?(app_arg) ? app_arg : File.join(BenchConfig::ROOT, app_arg)
abort "no such app dir: #{root}" unless Dir.exist?(root)

def write(path, body)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path, body)
  puts "  wrote #{path.sub(Dir.pwd + '/', '')}"
end

services = {
  "h" => [],
  "g" => [],
  "f" => [],
  "d" => ["services.h"],
  "e" => ["services.h"],
  "a" => ["services.d", "services.e"],
  "b" => ["services.e", "services.f"],
  "c" => ["services.f", "services.g"],
  "aggregator" => ["services.a", "services.b", "services.c"]
}

services.each do |name, deps|
  klass = name.split("_").map(&:capitalize).join
  method_names = deps.map { |d| d.split(".").last }
  deps_line = deps.empty? ? "" : "      include Deps[#{deps.map { |d| %("#{d}") }.join(", ")}]\n\n"
  body =
    if deps.empty?
      # Leaf: a touch of trivial work.
      "      def call(n) = n + #{name.bytes.sum % 7}\n"
    else
      "      def call(n) = #{method_names.map { |m| "#{m}.call(n)" }.join(' + ')}\n"
    end

  write File.join(root, "app", "services", "#{name}.rb"), <<~RUBY
    # frozen_string_literal: true

    module #{ns}
      module Services
        class #{klass}
    #{deps_line}#{body.gsub(/^/, '  ').rstrip}
        end
      end
    end
  RUBY
end

# View component + template.
write File.join(root, "app", "views", "report.rb"), <<~RUBY
  # frozen_string_literal: true

  module #{ns}
    module Views
      class Report < #{ns}::View
        config.template = "report"

        expose :total
        expose :items
      end
    end
  end
RUBY

write File.join(root, "app", "templates", "report.html.erb"), <<~ERB
  <section>
    <h1>Total: <%= total %></h1>
    <ul>
    <% items.each do |item| %>
      <li><%= item %></li>
    <% end %>
    </ul>
  </section>
ERB

# Work action: resolves the graph and renders the view (the full stack).
write File.join(root, "app", "actions", "work.rb"), <<~RUBY
  # frozen_string_literal: true

  module #{ns}
    module Actions
      class Work < #{ns}::Action
        include Deps["services.aggregator", "views.report"]

        def handle(request, response)
          total = aggregator.call(10)
          response.body = report.call(total: total, items: %w[one two three]).to_s
        end
      end
    end
  end
RUBY

# Route for the full-stack endpoint.
write File.join(root, "config", "routes.rb"), <<~RUBY
  # frozen_string_literal: true

  module #{ns}
    class Routes < Hanami::Routes
      get "/work", to: "work"
    end
  end
RUBY

puts "done for #{app_arg} (namespace #{ns})"
