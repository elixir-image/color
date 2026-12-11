# Pins each optional dependency in mix.exs to the lowest version its
# requirement allows, for the minimum-dependencies job of the CI workflow.
# A pin that no longer satisfies its requirement stops the run, so a floor
# raised in mix.exs cannot leave the job testing a version consumers can
# no longer get. Lower a floor in mix.exs only together with its pin here.
#
#   elixir .github/scripts/pin_minimum_dependencies.exs

floors = [
  plug: "1.15.0",
  bandit: "1.5.0"
]

pin = fn {name, version}, source ->
  pattern = Regex.compile!(~s/\\{:#{name}, "([^"]*)"/)

  case Regex.run(pattern, source) do
    [_dependency, requirement] ->
      if Version.match?(version, requirement) do
        IO.puts("#{name}: #{requirement} -> == #{version}")
        Regex.replace(pattern, source, ~s/{:#{name}, "== #{version}"/, global: false)
      else
        IO.puts(:stderr, "#{name} #{version} does not satisfy #{inspect(requirement)} in mix.exs")
        System.halt(1)
      end

    nil ->
      IO.puts(:stderr, "#{name} is not a dependency in mix.exs")
      System.halt(1)
  end
end

pinned = Enum.reduce(floors, File.read!("mix.exs"), pin)

File.write!("mix.exs", pinned)
