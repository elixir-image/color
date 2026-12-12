defmodule Color.Palette.KMeansTest do
  use ExUnit.Case, async: true

  alias Color.Palette.KMeans

  doctest Color.Palette.KMeans

  # Three tight groups of points around known centres, each point offset
  # by a small deterministic amount.
  @centres [{0.2, 0.05, -0.05}, {0.6, -0.1, 0.1}, {0.9, 0.0, 0.0}]

  defp blobs do
    offsets = for dl <- [-0.01, 0.0, 0.01], da <- [-0.005, 0.005], do: {dl, da}

    for {l, a, b} <- @centres, {dl, da} <- offsets do
      {{l + dl, a + da, b - da}, 1}
    end
  end

  defp close?({l1, a1, b1}, {l2, a2, b2}) do
    abs(l1 - l2) < 1.0e-9 and abs(a1 - a2) < 1.0e-9 and abs(b1 - b2) < 1.0e-9
  end

  describe "fit/3" do
    test "recovers well-separated groups as their weighted means" do
      assert {:ok, clusters} = KMeans.fit(blobs(), 3)
      assert length(clusters) == 3

      for centre <- @centres do
        assert Enum.any?(clusters, &close?(&1.centroid, centre))
      end

      assert Enum.all?(clusters, &(&1.mass == 6.0))
    end

    test "a centroid is the weighted mean of its points" do
      points = [{{0.2, 0.0, 0.0}, 3}, {{0.4, 0.0, 0.0}, 1}, {{0.9, 0.0, 0.0}, 1}]

      assert {:ok, [heavy, light]} = KMeans.fit(points, 2)
      assert close?(heavy.centroid, {0.25, 0.0, 0.0})
      assert heavy.mass == 4.0
      assert close?(light.centroid, {0.9, 0.0, 0.0})
    end

    test "returns clusters heaviest first" do
      assert {:ok, clusters} = KMeans.fit([{{0.1, 0.0, 0.0}, 1}, {{0.9, 0.0, 0.0}, 5}], 2)
      assert Enum.map(clusters, & &1.mass) == [5.0, 1.0]
    end

    test "the same seed gives the same clusters" do
      points =
        for i <- 1..200, do: {{rem(i * 37, 100) / 100, rem(i * 11, 20) / 100 - 0.1, 0.0}, 1}

      assert KMeans.fit(points, 6, seed: 7) == KMeans.fit(points, 6, seed: 7)
      assert KMeans.fit(points, 6) == KMeans.fit(points, 6, seed: 0)
    end

    test "returns fewer clusters than k when there are fewer distinct points" do
      points = [{{0.5, 0.0, 0.0}, 1}, {{0.5, 0.0, 0.0}, 2}, {{0.7, 0.0, 0.0}, 1}]

      assert {:ok, clusters} = KMeans.fit(points, 5)
      assert length(clusters) == 2
      assert Enum.map(clusters, & &1.mass) == [3.0, 1.0]
    end

    test "returns no clusters for no points" do
      assert KMeans.fit([], 3) == {:ok, []}
    end

    test "ignores points with zero weight" do
      assert KMeans.fit([{{0.5, 0.0, 0.0}, 0}], 3) == {:ok, []}

      assert {:ok, [cluster]} = KMeans.fit([{{0.5, 0.0, 0.0}, 0}, {{0.2, 0.0, 0.0}, 1}], 3)
      assert close?(cluster.centroid, {0.2, 0.0, 0.0})
    end

    test ":ab_weight changes which points group together" do
      # Two points differ only in lightness and one only in chroma. With
      # chroma weighted lightly the lightness pair is the farther apart;
      # weighted heavily, the chroma point is.
      points = [{{0.3, 0.0, 0.0}, 1}, {{0.5, 0.0, 0.0}, 1}, {{0.3, 0.15, 0.0}, 1}]

      assert {:ok, light} = KMeans.fit(points, 2, ab_weight: 0.1)
      assert {:ok, heavy} = KMeans.fit(points, 2, ab_weight: 10.0)

      assert Enum.sort(Enum.map(light, & &1.mass)) == [1.0, 2.0]
      assert Enum.any?(light, &close?(&1.centroid, {0.5, 0.0, 0.0}))
      assert Enum.any?(heavy, &close?(&1.centroid, {0.3, 0.15, 0.0}))
    end

    # A point skipped on a wrong bound would be left in the wrong cluster,
    # and the result would not be a fixed point of Lloyd's algorithm.
    test "converges to a fixed point: every point is with its nearest centroid" do
      points =
        for i <- 1..600 do
          {{rem(i * 7919, 1000) / 1000, rem(i * 104_729, 400) / 1000 - 0.2,
            rem(i * 1_299_709, 400) / 1000 - 0.2}, rem(i, 5) + 1}
        end

      ab_weight = 2.0

      assert {:ok, clusters} =
               KMeans.fit(points, 9, tolerance: 0.0, max_iterations: 1000, ab_weight: ab_weight)

      centroids = Enum.map(clusters, & &1.centroid)

      distance = fn {l1, a1, b1}, {l2, a2, b2} ->
        (l1 - l2) ** 2 + ab_weight * ((a1 - a2) ** 2 + (b1 - b2) ** 2)
      end

      groups =
        Enum.group_by(points, fn {oklab, _weight} ->
          Enum.min_by(centroids, &distance.(oklab, &1))
        end)

      for %{centroid: centroid, mass: mass} <- clusters do
        members = Map.fetch!(groups, centroid)
        total = Enum.sum(Enum.map(members, fn {_oklab, weight} -> weight end))

        mean =
          members
          |> Enum.map(fn {{l, a, b}, weight} -> {l * weight, a * weight, b * weight} end)
          |> Enum.reduce(fn {l, a, b}, {sl, sa, sb} -> {sl + l, sa + a, sb + b} end)
          |> then(fn {l, a, b} -> {l / total, a / total, b / total} end)

        assert total == mass
        assert close?(mean, centroid)
      end
    end

    test "stops at :max_iterations" do
      assert {:ok, clusters} = KMeans.fit(blobs(), 3, max_iterations: 1)
      assert length(clusters) == 3
    end
  end

  describe "fit/3 with invalid input" do
    test "options that are not a keyword list" do
      points = [{[0.5, 0.0, 0.0], 1.0}]

      for options <- [[nil], [:x], [{"seed", 1}], nil, :x] do
        assert {:error, %Color.PaletteError{reason: :invalid_options}} =
                 KMeans.fit(points, 1, options)
      end
    end

    test "returns an error for an invalid k" do
      for k <- [0, -1, 1.5, "3", nil] do
        assert {:error, %Color.PaletteError{reason: :invalid_k}} = KMeans.fit(blobs(), k)
      end
    end

    test "returns an error for invalid points" do
      for points <- [
            nil,
            "points",
            %{},
            [{0.5, 1}],
            [{{0.5, 0.0}, 1}],
            [{{0.5, 0.0, 0.0}, -1}],
            [{{0.5, 0.0, 0.0}, :one}],
            [{{"0.5", 0.0, 0.0}, 1}]
          ] do
        assert {:error, %Color.PaletteError{reason: :invalid_points}} = KMeans.fit(points, 2)
      end
    end

    test "returns an error for an unknown option" do
      assert {:error, %Color.PaletteError{reason: :unknown_option}} =
               KMeans.fit(blobs(), 2, iterations: 5)
    end

    test "returns an error for invalid option values" do
      for options <- [
            [ab_weight: 0],
            [ab_weight: "2"],
            [seed: 1.5],
            [max_iterations: 0],
            [tolerance: -1.0]
          ] do
        assert {:error, %Color.PaletteError{reason: :invalid_option}} =
                 KMeans.fit(blobs(), 2, options)
      end
    end

    test "returns an error for options that are not a keyword list" do
      assert {:error, %Color.PaletteError{reason: :invalid_options}} =
               KMeans.fit(blobs(), 2, %{seed: 1})
    end
  end
end
