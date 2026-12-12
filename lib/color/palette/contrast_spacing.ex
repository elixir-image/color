defmodule Color.Palette.ContrastSpacing do
  @moduledoc false

  # Works out how light or dark each stop of a `Color.Palette.ContrastScale`
  # may be for every two stops at least `apart` labels apart to have a
  # contrast of at least `ratio`, with the seed fixed at one of them.
  #
  # A scale runs from the background towards black or towards white.
  # A stop's `position` is its luminance, negated for a scale that runs
  # towards black, so positions always increase along the scale. Both
  # metrics depend on luminance alone and grow with the distance between
  # two positions, so each stop has a lowest and a highest position the
  # guarantee allows, and any choice between them can be completed.

  alias Color.Contrast

  # Halvings of the luminance range, to the precision of a float.
  @iterations 60
  @ratio_iterations 24

  # The highest positions are worked out for a ratio this much larger
  # than the one kept, so that each stop has a range to choose a color
  # from. Rounding to hex moves the contrast of two colors by up to 2%.
  @headroom 1.02

  defstruct [:labels, :apart, :metric, :direction, :first, :last]

  @type t :: %__MODULE__{
          labels: [number()],
          apart: number(),
          metric: :wcag | :apca,
          direction: 1 | -1,
          first: float(),
          last: float()
        }

  @type position :: float()

  # The lowest and highest position of a color and of its hex form.
  @type extent :: {position(), position()}

  @spec new([number()], number(), :wcag | :apca, Color.SRGB.t()) :: t()
  def new(labels, apart, metric, background) do
    black = Contrast.luminance("black", metric)
    white = Contrast.luminance("white", metric)
    level = Contrast.luminance(background, metric)

    {direction, first, last} =
      if contrast(level, black, metric) >= contrast(level, white, metric) do
        {-1, -white, -black}
      else
        {1, black, white}
      end

    %__MODULE__{
      labels: Enum.sort(labels),
      apart: apart,
      metric: metric,
      direction: direction,
      first: first,
      last: last
    }
  end

  # The contrast of two luminances. An APCA value depends on which of
  # the two is the text, so this is the lower of the two.
  @spec contrast(float(), float(), :wcag | :apca) :: float()
  def contrast(a, b, :wcag) do
    Contrast.luminance_contrast(a, b, :wcag)
  end

  def contrast(a, b, :apca) do
    min(
      abs(Contrast.luminance_contrast(a, b, :apca)),
      abs(Contrast.luminance_contrast(b, a, :apca))
    )
  end

  @spec position(t(), Color.input()) :: position()
  def position(%__MODULE__{} = spacing, color) do
    spacing.direction * Contrast.luminance(color, spacing.metric)
  end

  # A color is written as eight-bit hex by `to_css/2`, so the guarantee
  # is kept for both the color and what it rounds to.
  @spec extent(t(), Color.t()) :: extent()
  def extent(%__MODULE__{} = spacing, color) do
    exact = position(spacing, color)
    rounded = position(spacing, Color.to_hex!(color))
    {min(exact, rounded), max(exact, rounded)}
  end

  # The position beyond `from` where the contrast between the two first
  # reaches `ratio`, or `nil` when the scale ends before it does.
  @spec beyond(t(), position(), number()) :: position() | nil
  def beyond(%__MODULE__{last: last} = spacing, from, ratio) do
    if reaches?(spacing, from, last, ratio) do
      bisect(from, last, &reaches?(spacing, from, &1, ratio), @iterations)
    end
  end

  # The same before `from`.
  defp before(%__MODULE__{first: first} = spacing, from, ratio) do
    if reaches?(spacing, from, first, ratio) do
      bisect(from, first, &reaches?(spacing, from, &1, ratio), @iterations)
    end
  end

  defp reaches?(spacing, a, b, ratio) do
    contrast(abs(a), abs(b), spacing.metric) >= ratio
  end

  # `reached` always satisfies `reached?`.
  defp bisect(_missed, reached, _reached?, 0) do
    reached
  end

  defp bisect(missed, reached, reached?, iterations) do
    middle = (missed + reached) / 2

    if reached?.(middle) do
      bisect(missed, middle, reached?, iterations - 1)
    else
      bisect(middle, reached, reached?, iterations - 1)
    end
  end

  # Chooses the stop for the seed: the first of `candidates` the ratio
  # allows it at. When none does, the ratio is lowered until one does.
  # Returns the stop, the ratio, and the highest position of each stop.
  @spec place(t(), number(), extent(), [number()]) ::
          {number(), number(), %{number() => position()}}
  def place(%__MODULE__{} = spacing, ratio, seed, candidates) do
    seed = within(spacing, seed)
    largest = largest_ratio(spacing, with_headroom(spacing, ratio), seed, candidates)
    {:ok, label} = seed_stop(spacing, largest, seed, candidates)
    {:ok, ceilings} = ceilings(spacing, largest, {label, elem(seed, 0)})

    if largest >= ratio do
      {label, ratio, ceilings}
    else
      {label, without_headroom(spacing, largest), ceilings}
    end
  end

  defp largest_ratio(spacing, ratio, seed, candidates) do
    fits? = &match?({:ok, _label}, seed_stop(spacing, &1, seed, candidates))

    if fits?.(ratio) do
      ratio
    else
      bisect(ratio, no_contrast(spacing.metric), fits?, @ratio_iterations)
    end
  end

  # The headroom applies to the part of a ratio above no contrast.
  defp with_headroom(spacing, ratio) do
    none = no_contrast(spacing.metric)
    none + (ratio - none) * @headroom
  end

  defp without_headroom(spacing, ratio) do
    none = no_contrast(spacing.metric)
    none + (ratio - none) / @headroom
  end

  defp within(%__MODULE__{first: first, last: last}, {low, high}) do
    {clamp(low, first, last), clamp(high, first, last)}
  end

  defp clamp(value, first, last) do
    value
    |> max(first)
    |> min(last)
  end

  defp no_contrast(:wcag) do
    1.0
  end

  defp no_contrast(:apca) do
    0.0
  end

  defp seed_stop(spacing, ratio, {low, high}, candidates) do
    with {:ok, floors} <- floors(spacing, ratio),
         {:ok, ceilings} <- ceilings(spacing, ratio, nil) do
      case Enum.find(candidates, &(floors[&1] <= low and high <= ceilings[&1])) do
        nil -> :error
        label -> {:ok, label}
      end
    end
  end

  # The lowest position of each stop, when every stop before it is as
  # near the start of the scale as it can be.
  defp floors(spacing, ratio) do
    limits(spacing.labels, spacing.first, fn label, limits, _previous ->
      case List.last(partners(spacing, label)) do
        nil -> spacing.first
        partner -> beyond(spacing, limits[partner], ratio)
      end
    end)
  end

  # The highest position of each stop, when every stop after it is as
  # near the end of the scale as it can be. `seed` is `{label, position}`
  # for a seed that has its stop, and `nil` before it does.
  defp ceilings(spacing, ratio, seed) do
    labels = Enum.reverse(spacing.labels)

    limits(labels, spacing.last, fn label, limits, previous ->
      limit =
        case List.last(Enum.take_while(labels, &(&1 - label >= spacing.apart))) do
          nil -> spacing.last
          partner -> before(spacing, limits[partner], ratio)
        end

      lowest([limit, previous, seed_position(seed, label)])
    end)
  end

  defp seed_position({label, position}, label) do
    position
  end

  defp seed_position(_seed, _label) do
    :none
  end

  # `nil`, for a limit past the start of the scale, is kept. `:none`
  # sorts after every number.
  defp lowest([nil | _positions]) do
    nil
  end

  defp lowest(positions) do
    Enum.min(positions)
  end

  # `ratio` when every two stops at least `apart` labels apart have it,
  # and the lowest contrast there is between two of them when not.
  @spec held_ratio(t(), %{number() => Color.t()}, number()) :: number()
  def held_ratio(%__MODULE__{} = spacing, colors, ratio) do
    extents =
      Enum.map(spacing.labels, fn label ->
        color = Map.fetch!(colors, label)

        {label, Contrast.luminance(color, spacing.metric),
         Contrast.luminance(Color.to_hex!(color), spacing.metric)}
      end)

    contrasts =
      for {a, exact_a, rounded_a} <- extents,
          {b, exact_b, rounded_b} <- extents,
          b - a >= spacing.apart,
          {from, to} <- [{exact_a, exact_b}, {rounded_a, rounded_b}] do
        contrast(from, to, spacing.metric)
      end

    # A seed far outside sRGB can have a luminance below black's.
    [ratio | contrasts]
    |> Enum.min()
    |> max(no_contrast(spacing.metric))
  end

  # The stops before `label` that are at least `apart` from it.
  @spec partners(t(), number()) :: [number()]
  def partners(%__MODULE__{} = spacing, label) do
    Enum.take_while(spacing.labels, &(label - &1 >= spacing.apart))
  end

  defp limits(labels, start, limit) do
    result =
      Enum.reduce_while(labels, {%{}, start}, fn label, {limits, previous} ->
        case limit.(label, limits, previous) do
          nil -> {:halt, :error}
          position -> {:cont, {Map.put(limits, label, position), position}}
        end
      end)

    case result do
      {limits, _previous} -> {:ok, limits}
      :error -> :error
    end
  end
end
