defmodule Color.Palette.KMeans do
  @moduledoc """
  Weighted k-means clustering of colours in Oklab.

  The public API is `fit/3`, which groups a list of weighted
  Oklab points into at most `k` clusters and returns each
  cluster's centroid and mass.

  Each point carries a weight, so a caller can cluster a colour
  histogram rather than every individual colour: a bin holding
  the mean colour of its pixels, weighted by how many pixels fell
  into it, stands in for all of them. Clustering a few thousand
  weighted bins gives centroids within a fraction of a percent of
  clustering every pixel, at a small fraction of the cost. This is
  how the [`:image`](https://hex.pm/packages/image) library
  extracts palettes.

  The algorithm is Lloyd's, seeded with k-means++:

  * **Seeding** picks the heaviest point as the first centroid,
    then each further centroid at random with probability
    proportional to its weight times its squared distance from
    the nearest centroid already chosen. The random choices are
    drawn from an explicit `:seed`, so the same input and seed
    always give the same clusters.

  * **Iteration** assigns every point to its nearest centroid and
    moves each centroid to the weighted mean of its points, until
    no point changes cluster, no centroid moves further than
    `:tolerance`, or `:max_iterations` is reached. Hamerly's
    distance bounds let most points skip the distance calculations
    in most rounds without changing the result.

  ## Distance

  Distance is Euclidean in Oklab with the chromatic axes scaled by
  `ab_weight`, the same metric `Color.Palette.Cluster` uses:

      d² = ΔL² + ab_weight · (Δa² + Δb²)

  The result can be passed on to `Color.Palette.Cluster.merge_until/3`
  to merge near-duplicate clusters.

  """

  @default_ab_weight 2.0
  @default_seed 0
  @default_max_iterations 100
  @default_tolerance 1.0e-4

  # A distance larger than any two Oklab points can be apart.
  @far 1.0e300

  @known_options [
    ab_weight: @default_ab_weight,
    seed: @default_seed,
    max_iterations: @default_max_iterations,
    tolerance: @default_tolerance
  ]

  @typedoc """
  An Oklab coordinate `{l, a, b}`.

  """
  @type oklab :: {number(), number(), number()}

  @typedoc """
  A point to cluster: an Oklab coordinate and its non-negative
  weight.

  """
  @type point :: {oklab(), number()}

  @typedoc """
  A cluster: its centroid in Oklab and its mass, the sum of the
  weights of its points.

  """
  @type cluster :: %{required(:centroid) => oklab(), required(:mass) => float()}

  @doc """
  Clusters weighted Oklab points with k-means.

  ### Arguments

  * `points` is a list of `{{l, a, b}, weight}` tuples, where
    `{l, a, b}` is an Oklab coordinate and `weight` is a
    non-negative number. Points with a weight of zero are ignored.

  * `k` is the maximum number of clusters, a positive integer.

  * `options` is a keyword list of options.

  ### Options

  * `:ab_weight` is the multiplier on the chromatic axes `(a, b)`
    in the distance metric, relative to lightness `L`. The default
    is `2.0`.

  * `:seed` is an integer that seeds the random choices made when
    picking the initial centroids. The same points and seed always
    give the same clusters. The default is `0`.

  * `:max_iterations` is the largest number of assignment and
    update rounds. The default is `100`.

  * `:tolerance` is the centroid movement, in the weighted Oklab
    distance, below which the clusters are taken to have
    converged. The default is `1.0e-4`.

  ### Returns

  * `{:ok, clusters}` where `clusters` is a list of at most `k`
    `t:cluster/0` maps, heaviest first. There are fewer than `k`
    when there are fewer than `k` distinct points, and none when
    `points` is empty, or

  * `{:error, %Color.PaletteError{}}` when the points, `k` or an
    option is invalid.

  ### Examples

      iex> points = [{{0.2, 0.0, 0.0}, 3}, {{0.21, 0.0, 0.0}, 1}, {{0.9, 0.1, 0.0}, 2}]
      iex> {:ok, clusters} = Color.Palette.KMeans.fit(points, 2)
      iex> Enum.map(clusters, & &1.mass)
      [4.0, 2.0]

      iex> Color.Palette.KMeans.fit([{{0.5, 0.0, 0.0}, 1}], 0)
      {:error, %Color.PaletteError{reason: :invalid_k, detail: "k must be a positive integer. Found 0"}}

  """
  @spec fit([point()], pos_integer(), keyword()) ::
          {:ok, [cluster()]} | {:error, Color.PaletteError.t()}
  def fit(points, k, options \\ []) do
    with {:ok, options} <- validate_options(options),
         {:ok, k} <- validate_k(k),
         {:ok, points} <- validate_points(points) do
      {:ok, cluster(points, k, options)}
    end
  end

  # ---- clustering -------------------------------------------------------
  #
  # The chromatic axes are scaled by √ab_weight up front, so the inner
  # loops use plain Euclidean distance, and unscaled on the way out.
  # Points become `{l, a, b, weight}` tuples and centroids `{l, a, b}`
  # tuples, held in a tuple indexed by cluster.

  defp cluster([], _k, _options) do
    []
  end

  defp cluster(points, k, options) do
    scale = :math.sqrt(options[:ab_weight])

    scaled =
      Enum.map(points, fn {{l, a, b}, weight} -> {l, a * scale, b * scale, weight * 1.0} end)

    random = :rand.seed_s(:exsss, options[:seed])

    seeds =
      scaled
      |> seed_centroids(min(k, length(scaled)), random)
      |> List.to_tuple()

    states = Enum.map(scaled, &initial_state(&1, seeds))

    {centroids, masses} = iterate(states, seeds, options[:max_iterations], options[:tolerance])

    centroids
    |> Enum.zip(masses)
    |> Enum.reject(fn {_centroid, mass} -> mass == 0 end)
    |> Enum.sort_by(fn {_centroid, mass} -> mass end, :desc)
    |> Enum.map(fn {{l, a, b}, mass} -> %{centroid: {l, a / scale, b / scale}, mass: mass} end)
  end

  # k-means++: the heaviest point first, then each further centroid with
  # probability proportional to weight × squared distance to the nearest
  # centroid so far. Stops early when every point coincides with a
  # centroid, which is how fewer than k distinct points give fewer than
  # k clusters.
  defp seed_centroids(points, k, random) do
    first = Enum.max_by(points, fn {_l, _a, _b, weight} -> weight end)
    distances = Enum.map(points, &distance(&1, first))
    seed_more(points, distances, [centroid_of(first)], k - 1, random)
  end

  defp seed_more(_points, _distances, centroids, 0, _random) do
    Enum.reverse(centroids)
  end

  defp seed_more(points, distances, centroids, remaining, random) do
    total = weighted_total(points, distances)

    if total == 0 do
      Enum.reverse(centroids)
    else
      {uniform, random} = :rand.uniform_s(random)
      chosen = pick(points, distances, uniform * total)
      distances = Enum.zip_with(points, distances, &min(distance(&1, chosen), &2))
      seed_more(points, distances, [centroid_of(chosen) | centroids], remaining - 1, random)
    end
  end

  defp weighted_total(points, distances) do
    points
    |> Enum.zip_with(distances, fn {_l, _a, _b, weight}, distance -> weight * distance end)
    |> Enum.sum()
  end

  defp pick([point], [_distance], _target) do
    point
  end

  defp pick([{_l, _a, _b, weight} = point | points], [distance | distances], target) do
    score = weight * distance

    if target <= score and score > 0 do
      point
    else
      pick(points, distances, target - score)
    end
  end

  # Lloyd's iterations with Hamerly's bounds. Each point's state is
  # `{point, assigned, upper, lower}`: the index of its centroid, an upper
  # bound on its distance to that centroid and a lower bound on its
  # distance to every other. A point cannot change cluster while its upper
  # bound is below both its lower bound and half the distance from its
  # centroid to the nearest other centroid, so most points skip the
  # distance calculations in most rounds.
  defp iterate(states, centroids, iterations_left, tolerance) do
    {updated, masses} = update_centroids(states, centroids)
    moves = movements(centroids, updated)

    if iterations_left <= 1 or largest(moves) <= tolerance do
      {Tuple.to_list(updated), masses}
    else
      reassign_all(states, updated, masses, moves, {iterations_left, tolerance})
    end
  end

  defp reassign_all(states, centroids, masses, moves, {iterations_left, tolerance}) do
    separations = half_separations(centroids)

    {states, changed?} =
      states
      |> loosen_bounds(moves)
      |> Enum.map_reduce(false, &reassign(&1, &2, centroids, separations))

    if changed? do
      iterate(states, centroids, iterations_left - 1, tolerance)
    else
      {Tuple.to_list(centroids), masses}
    end
  end

  defp initial_state(point, centroids) do
    {index, nearest, second} = scan(point, centroids)
    {point, index, nearest, second}
  end

  defp reassign({point, assigned, upper, lower} = state, changed?, centroids, separations) do
    bound = max(elem(separations, assigned), lower)

    if upper <= bound do
      {state, changed?}
    else
      tighten(point, assigned, lower, bound, changed?, centroids)
    end
  end

  # The upper bound may have drifted above the true distance, so recompute
  # it before falling back to a full scan of the centroids.
  defp tighten(point, assigned, lower, bound, changed?, centroids) do
    upper = point_distance(point, elem(centroids, assigned))

    if upper <= bound do
      {{point, assigned, upper, lower}, changed?}
    else
      {index, nearest, second} = scan(point, centroids)
      {{point, index, nearest, second}, changed? or index != assigned}
    end
  end

  # The nearest centroid's index, its distance and the distance to the
  # second nearest.
  defp scan(point, centroids) do
    scan(point, centroids, tuple_size(centroids) - 1, 0, @far, @far)
  end

  defp scan(_point, _centroids, -1, best_index, best, second) do
    {best_index, best, second}
  end

  defp scan(point, centroids, index, best_index, best, second) do
    candidate = point_distance(point, elem(centroids, index))

    cond do
      candidate < best -> scan(point, centroids, index - 1, index, candidate, best)
      candidate < second -> scan(point, centroids, index - 1, best_index, best, candidate)
      true -> scan(point, centroids, index - 1, best_index, best, second)
    end
  end

  # After the centroids move, a point's upper bound grows by its own
  # centroid's move and its lower bound shrinks by the largest move of any
  # other centroid.
  defp loosen_bounds(states, moves) do
    {largest_index, largest, runner_up} = two_largest(moves)

    Enum.map(states, fn {point, assigned, upper, lower} ->
      drop = other_move(assigned, largest_index, largest, runner_up)
      {point, assigned, upper + elem(moves, assigned), max(lower - drop, 0.0)}
    end)
  end

  defp other_move(assigned, assigned, _largest, runner_up) do
    runner_up
  end

  defp other_move(_assigned, _largest_index, largest, _runner_up) do
    largest
  end

  defp two_largest(moves) do
    moves
    |> Tuple.to_list()
    |> Enum.with_index()
    |> Enum.reduce({0, 0.0, 0.0}, fn
      {move, index}, {_index, largest, _runner_up} when move > largest -> {index, move, largest}
      {move, _index}, {index, largest, runner_up} when move > runner_up -> {index, largest, move}
      _other, acc -> acc
    end)
  end

  # Half the distance from each centroid to its nearest neighbour.
  defp half_separations(centroids) do
    indexed =
      centroids
      |> Tuple.to_list()
      |> Enum.with_index()

    indexed
    |> Enum.map(fn {centroid, index} -> 0.5 * nearest_other(centroid, index, indexed) end)
    |> List.to_tuple()
  end

  defp nearest_other(centroid, index, indexed) do
    indexed
    |> Enum.reject(fn {_other, other_index} -> other_index == index end)
    |> Enum.map(fn {other, _other_index} -> :math.sqrt(centroid_distance(centroid, other)) end)
    |> Enum.min(fn -> @far end)
  end

  # Each centroid moves to the weighted mean of its points. A centroid
  # with no points keeps its place and has no mass.
  defp update_centroids(states, centroids) do
    empty = Tuple.duplicate({0.0, 0.0, 0.0, 0.0}, tuple_size(centroids))

    sums =
      states
      |> Enum.reduce(empty, fn {{l, a, b, weight}, index, _upper, _lower}, sums ->
        {mass, sum_l, sum_a, sum_b} = elem(sums, index)

        put_elem(
          sums,
          index,
          {mass + weight, sum_l + l * weight, sum_a + a * weight, sum_b + b * weight}
        )
      end)
      |> Tuple.to_list()

    {updated, masses} =
      sums
      |> Enum.zip(Tuple.to_list(centroids))
      |> Enum.map(&mean_or_previous/1)
      |> Enum.unzip()

    {List.to_tuple(updated), masses}
  end

  defp mean_or_previous({{mass, _sum_l, _sum_a, _sum_b}, centroid}) when mass == 0 do
    {centroid, 0.0}
  end

  defp mean_or_previous({{mass, sum_l, sum_a, sum_b}, _centroid}) do
    {{sum_l / mass, sum_a / mass, sum_b / mass}, mass}
  end

  defp movements(centroids, updated) do
    centroids
    |> Tuple.to_list()
    |> Enum.zip_with(Tuple.to_list(updated), &:math.sqrt(centroid_distance(&1, &2)))
    |> List.to_tuple()
  end

  defp largest(moves) do
    moves
    |> Tuple.to_list()
    |> Enum.max()
  end

  defp point_distance(point, centroid) do
    :math.sqrt(distance(point, centroid))
  end

  defp distance({l, a, b, _weight}, {centroid_l, centroid_a, centroid_b}) do
    centroid_distance({l, a, b}, {centroid_l, centroid_a, centroid_b})
  end

  defp distance({l, a, b, _weight}, {other_l, other_a, other_b, _other_weight}) do
    centroid_distance({l, a, b}, {other_l, other_a, other_b})
  end

  defp centroid_distance({l1, a1, b1}, {l2, a2, b2}) do
    delta_l = l1 - l2
    delta_a = a1 - a2
    delta_b = b1 - b2
    delta_l * delta_l + delta_a * delta_a + delta_b * delta_b
  end

  defp centroid_of({l, a, b, _weight}) do
    {l, a, b}
  end

  # ---- validation -------------------------------------------------------

  defp validate_options(options) do
    if Keyword.keyword?(options) do
      validate_known_options(options)
    else
      {:error,
       error(:invalid_options, "Options must be a keyword list. Found #{inspect(options)}")}
    end
  end

  defp validate_known_options(options) do
    case Keyword.validate(options, @known_options) do
      {:ok, options} -> check_option_values(options)
      {:error, unknown} -> {:error, error(:unknown_option, "Unknown options #{inspect(unknown)}")}
    end
  end

  defp check_option_values(options) do
    ab_weight = options[:ab_weight]
    seed = options[:seed]
    max_iterations = options[:max_iterations]
    tolerance = options[:tolerance]

    cond do
      not (is_number(ab_weight) and ab_weight > 0) ->
        {:error, option_error(:ab_weight, "a positive number", ab_weight)}

      not is_integer(seed) ->
        {:error, option_error(:seed, "an integer", seed)}

      not (is_integer(max_iterations) and max_iterations > 0) ->
        {:error, option_error(:max_iterations, "a positive integer", max_iterations)}

      not (is_number(tolerance) and tolerance >= 0) ->
        {:error, option_error(:tolerance, "a non-negative number", tolerance)}

      true ->
        {:ok, options}
    end
  end

  defp option_error(key, expected, value) do
    error(:invalid_option, "#{inspect(key)} must be #{expected}. Found #{inspect(value)}")
  end

  defp validate_k(k) when is_integer(k) and k > 0 do
    {:ok, k}
  end

  defp validate_k(k) do
    {:error, error(:invalid_k, "k must be a positive integer. Found #{inspect(k)}")}
  end

  defp validate_points(points) when is_list(points) do
    if Enum.all?(points, &valid_point?/1) do
      {:ok, Enum.reject(points, fn {_oklab, weight} -> weight == 0 end)}
    else
      invalid = Enum.find(points, &(not valid_point?(&1)))

      {:error,
       error(:invalid_points, "Each point must be {{l, a, b}, weight}. Found #{inspect(invalid)}")}
    end
  end

  defp validate_points(points) do
    {:error, error(:invalid_points, "Points must be a list. Found #{inspect(points)}")}
  end

  defp valid_point?({{l, a, b}, weight})
       when is_number(l) and is_number(a) and is_number(b) and is_number(weight) and weight >= 0 do
    true
  end

  defp valid_point?(_other) do
    false
  end

  defp error(reason, detail) do
    %Color.PaletteError{reason: reason, detail: detail}
  end
end
