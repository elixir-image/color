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
    `:tolerance`, or `:max_iterations` is reached.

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
  # loops use plain squared Euclidean distance, and unscaled on the way
  # out. Points become `{l, a, b, weight}` tuples and centroids
  # `{l, a, b}` tuples.

  defp cluster([], _k, _options) do
    []
  end

  defp cluster(points, k, options) do
    scale = :math.sqrt(options[:ab_weight])

    scaled =
      Enum.map(points, fn {{l, a, b}, weight} -> {l, a * scale, b * scale, weight * 1.0} end)

    random = :rand.seed_s(:exsss, options[:seed])
    seeds = seed_centroids(scaled, min(k, length(scaled)), random)
    tolerance = options[:tolerance] * options[:tolerance]

    {centroids, masses} = iterate(scaled, seeds, nil, options[:max_iterations], tolerance)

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

  defp iterate(points, centroids, previous_assignments, iterations_left, tolerance) do
    assignments = Enum.map(points, &nearest(&1, centroids))
    {updated, masses} = update_centroids(points, assignments, centroids)

    converged? =
      assignments == previous_assignments or iterations_left <= 1 or
        largest_move(centroids, updated) <= tolerance

    if converged? do
      {updated, masses}
    else
      iterate(points, updated, assignments, iterations_left - 1, tolerance)
    end
  end

  # Each centroid moves to the weighted mean of its points. A centroid
  # with no points keeps its place and has no mass.
  defp update_centroids(points, assignments, centroids) do
    empty = Tuple.duplicate({0.0, 0.0, 0.0, 0.0}, length(centroids))

    sums =
      points
      |> Enum.zip(assignments)
      |> Enum.reduce(empty, fn {{l, a, b, weight}, index}, sums ->
        {mass, sum_l, sum_a, sum_b} = elem(sums, index)

        put_elem(
          sums,
          index,
          {mass + weight, sum_l + l * weight, sum_a + a * weight, sum_b + b * weight}
        )
      end)
      |> Tuple.to_list()

    sums
    |> Enum.zip(centroids)
    |> Enum.map(&mean_or_previous/1)
    |> Enum.unzip()
  end

  defp mean_or_previous({{mass, _sum_l, _sum_a, _sum_b}, centroid}) when mass == 0 do
    {centroid, 0.0}
  end

  defp mean_or_previous({{mass, sum_l, sum_a, sum_b}, _centroid}) do
    {{sum_l / mass, sum_a / mass, sum_b / mass}, mass}
  end

  defp largest_move(centroids, updated) do
    centroids
    |> Enum.zip_with(updated, &centroid_distance/2)
    |> Enum.max()
  end

  defp nearest(point, [first | rest]) do
    nearest(point, rest, 1, 0, distance(point, first))
  end

  defp nearest(_point, [], _index, best_index, _best_distance) do
    best_index
  end

  defp nearest(point, [centroid | rest], index, best_index, best_distance) do
    candidate = distance(point, centroid)

    if candidate < best_distance do
      nearest(point, rest, index + 1, index, candidate)
    else
      nearest(point, rest, index + 1, best_index, best_distance)
    end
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

  defp validate_options(options) when is_list(options) do
    case Keyword.validate(options, @known_options) do
      {:ok, options} -> check_option_values(options)
      {:error, unknown} -> {:error, error(:unknown_option, "Unknown options #{inspect(unknown)}")}
    end
  end

  defp validate_options(options) do
    {:error, error(:invalid_options, "Options must be a keyword list. Found #{inspect(options)}")}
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
