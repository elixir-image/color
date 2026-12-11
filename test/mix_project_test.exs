defmodule Color.MixProjectTest do
  use ExUnit.Case, async: true

  # Every documented module except the entry point `Color` belongs to a
  # docs group, so none lands in ExDoc's ungrouped catch-all.

  defp documented_modules do
    {:ok, modules} = :application.get_key(:color, :modules)

    for module <- modules,
        {:docs_v1, _, _, _, doc, _, _} <- [Code.fetch_docs(module)],
        doc != :hidden do
      module
    end
  end

  defp grouped?(module) do
    name = inspect(module)

    Enum.any?(Color.MixProject.groups_for_modules(), fn
      {_group, %Regex{} = pattern} -> Regex.match?(pattern, name)
      {_group, modules} -> module in modules
    end)
  end

  describe "groups_for_modules/0" do
    test "puts every documented module except Color in a group" do
      ungrouped =
        documented_modules()
        |> Enum.reject(&grouped?/1)
        |> Enum.sort()

      assert ungrouped == [Color]
    end

    test "names only documented modules" do
      documented = documented_modules()

      unknown =
        for {_group, modules} <- Color.MixProject.groups_for_modules(),
            is_list(modules),
            module <- modules,
            module not in documented do
          module
        end

      assert unknown == []
    end
  end
end
