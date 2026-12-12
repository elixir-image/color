defmodule Color.Palette.ContrastScale do
  @moduledoc """
  A **contrast-constrained tonal scale** — the hybrid algorithm
  described by Matt Ström-Awn in
  [*Generating colour palettes with math*](https://mattstromawn.com/writing/generating-color-palettes/).

  The scale is generated so that any two stops whose labels
  differ by at least `apart` satisfy a minimum contrast ratio
  against each other. For example, with the default
  `guarantee: {4.5, 500}`, stops 50 and 600 — or any other pair
  ≥ 500 apart — contrast ≥ 4.5 : 1 with each other. The seed is
  one of the stops, unchanged.

  The default guarantee holds for every seed inside sRGB. A
  stricter one may be out of reach: see "When the guarantee
  cannot hold" below.

  Unlike `Color.Palette.Tonal`, which produces visually-even
  lightness steps with no contrast guarantee, and
  `Color.Palette.Contrast`, which places stops at specific
  contrast targets with no between-stop invariant, this
  algorithm makes **pairwise contrast a structural property of
  the scale**.

  ## Algorithm

  Let `t = apart / (max_label − min_label)` — the fraction of
  the scale that the `apart` distance spans. For each stop with
  normalised position `p ∈ [0, 1]`:

  1. Compute the stop's target **contrast against the
     background**: `C(p) = ratio ^ (p / t)`. This places the
     lightest stop at contrast 1 (equal to background) and the
     darkest at `ratio ^ (1/t)`.

  2. Binary-search Oklch lightness for a colour that achieves
     `C(p)` against the background, holding the seed's hue and
     chroma approximately constant.

  3. Put the seed at the stop whose contrast is nearest to its
     own, and make the other stops lighter or darker where that
     is needed for every two stops `apart` labels apart to keep
     `ratio`. It is kept both by the colors and by the hex
     values they round to.

  Without the third step the invariant would hold for exact
  contrasts alone: for any two stops `i, j` with `|p_j − p_i| ≥
  t`, `contrast(i, j) = C_j / C_i ≥ ratio`.

  For `metric: :apca` the target is `ratio · p / t`, because APCA
  values add where WCAG ratios multiply, and `ratio` is kept
  whichever of the two stops is the text.

  ## When the guarantee cannot hold

  Black on white is 21 : 1, which limits what a scale can hold.
  `{4.5, 300}` needs 20.25 : 1 between stops 50 and 700 alone, so
  it fits only a seed that happens to lie at the right contrast.

  When no scale with the seed in it can hold the ratio asked for,
  or one could only just, with no room for rounding to hex, the
  scale keeps the seed and holds a lower ratio. The
  `:guarantee` field always has the ratio the stops do hold, so
  compare it with the ratio asked for:

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6", guarantee: {7.0, 400})
      iex> {ratio, 400} = palette.guarantee
      iex> ratio < 7.0
      true

  A background of medium lightness leaves little contrast on
  either side of it. The guarantee holds there too, but the stops
  gather near the background and near black or white.

  Hue drift (`hue_drift: true`) applies the paper's
  Bezold-Brücke compensation: `H(p) = H_base + 5 · (1 − p)`.

  ## When to reach for this

  * You want a Tailwind-style numeric scale *and* you want
    pairwise contrast guarantees built in.

  * You're building an accessible design system and you don't
    want to audit individual pairs after the fact.

  * You want light and dark modes to follow the same contrast
    rules by construction — generate the same seed against
    `background: "white"` and `background: "black"` and the
    invariant holds on both.

  For component states tied to specific ratios (resting 3 : 1,
  focus 4.5 : 1, disabled 1.3 : 1), `Color.Palette.Contrast` is
  still the right tool. For purely visual scales with no
  accessibility requirement, `Color.Palette.Tonal` produces
  smoother-looking results.

  ## Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6")
      iex> Map.keys(palette.stops) |> Enum.sort()
      [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6")
      iex> {ratio, apart} = palette.guarantee
      iex> {ratio, apart}
      {4.5, 500}

  """

  alias Color.Palette.ContrastSpacing
  alias Color.Palette.Input

  @default_stops [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]
  @default_guarantee {4.5, 500}
  @default_background "white"
  @default_metric :wcag
  @default_hue_drift false
  @default_gamut :SRGB

  @binary_search_iterations 24

  # The shares of the seed's chroma a stop is tried with.
  @chroma_shares [1.0, 0.5, 0.25, 0.0]

  # The logarithm of a contrast beyond any two colors.
  @max_log_contrast 10.0

  @valid_keys [:stops, :guarantee, :background, :metric, :hue_drift, :gamut, :name]
  @valid_metrics [:wcag, :apca]

  defstruct [
    :name,
    :seed,
    :seed_stop,
    :background,
    :guarantee,
    :metric,
    :stops,
    :achieved,
    :options
  ]

  @type guarantee :: {number(), number()}
  @type stop_label :: integer() | atom() | binary()

  @type t :: %__MODULE__{
          name: binary() | nil,
          seed: Color.SRGB.t(),
          seed_stop: stop_label(),
          background: Color.SRGB.t(),
          guarantee: guarantee(),
          metric: :wcag | :apca,
          stops: %{stop_label() => Color.SRGB.t()},
          achieved: %{stop_label() => number()},
          options: keyword()
        }

  @doc """
  Generates a contrast-constrained tonal scale.

  See the moduledoc for the algorithm.

  ### Arguments

  * `seed` is anything accepted by `Color.new/1`.

  ### Options

  * `:stops` is the list of numeric stop labels. Default
    `[50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]`.
    The labels **must be numeric** — the contrast invariant is
    defined in terms of label distance.

  * `:guarantee` is a `{ratio, apart}` tuple specifying the
    minimum contrast ratio that any two stops `apart` label units
    apart must satisfy. Default `{4.5, 500}` (WCAG AA body text).
    The palette's `:guarantee` field has a lower ratio when no
    scale with the seed in it can hold this one.

  * `:background` is the colour against which contrast is
    measured. Default `"white"`.

  * `:metric` is `:wcag` (default) or `:apca`. For `:apca`,
    `ratio` is interpreted as an APCA Lc value.

  * `:hue_drift` enables the paper's Bezold-Brücke
    compensation. Must be `true` or `false`. Default `false`.

  * `:gamut` is the gamut to map each stop into. Default
    `:SRGB`.

  * `:name` is an optional label.

  ### Returns

  * A `Color.Palette.ContrastScale` struct.

  Raises `Color.PaletteError` for an invalid seed color,
  `:background` or `:gamut`, or an option that is not valid.

  ### Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6", name: "blue")
      iex> palette.name
      "blue"
      iex> palette.seed_stop in Map.keys(palette.stops)
      true

  """
  @spec new(Color.input(), keyword()) :: t()
  def new(seed, options \\ []) do
    options = Input.options!(options)
    options = validate_options!(options)

    stops = Keyword.fetch!(options, :stops)
    {ratio, apart} = Keyword.fetch!(options, :guarantee)
    bg_input = Keyword.fetch!(options, :background)
    metric = Keyword.fetch!(options, :metric)
    hue_drift? = Keyword.fetch!(options, :hue_drift)
    gamut = Input.gamut!(Keyword.fetch!(options, :gamut))
    name = Keyword.get(options, :name)

    seed_srgb = Input.srgb!(seed, :invalid_seed, "Seed")
    seed_oklch = Input.oklch!(seed_srgb, :invalid_seed, "Seed")
    bg_srgb = Input.srgb!(bg_input, :invalid_background, "Background")

    {min_label, max_label} = Enum.min_max(stops)
    range = max(max_label - min_label, 1)
    spacing = ContrastSpacing.new(stops, apart, metric, bg_srgb)

    targets =
      Map.new(stops, fn label ->
        {label, target(spacing, bg_srgb, ratio, (label - min_label) / apart)}
      end)

    {seed_stop, placed_ratio, ceilings} =
      ContrastSpacing.place(
        spacing,
        ratio,
        ContrastSpacing.extent(spacing, seed_srgb),
        nearest_labels(targets, spacing, seed_srgb, bg_srgb)
      )

    color_at = fn label, depth, chroma ->
      hue = stop_hue(seed_oklch.h || 0.0, (label - min_label) / range, hue_drift?)
      color_at(spacing, depth, hue, chroma * (seed_oklch.c || 0.0), gamut)
    end

    stops_map =
      Enum.reduce(spacing.labels, %{seed_stop => seed_srgb}, fn label, colors ->
        Map.put_new_lazy(colors, label, fn ->
          window = {floor_of(spacing, colors, label, placed_ratio), ceilings[label]}
          find_stop(spacing, targets[label], window, &color_at.(label, &1, &2))
        end)
      end)

    achieved_map =
      Map.new(stops_map, fn {label, color} -> {label, measure(color, bg_srgb, metric)} end)

    %__MODULE__{
      name: name,
      seed: seed_srgb,
      seed_stop: seed_stop,
      background: bg_srgb,
      guarantee: {ContrastSpacing.held_ratio(spacing, stops_map, ratio), apart},
      metric: metric,
      stops: stops_map,
      achieved: achieved_map,
      options: options
    }
  end

  @doc """
  Fetches the colour at a given stop label.

  ### Arguments

  * `palette` is a `Color.Palette.ContrastScale` struct.

  * `label` is the stop label.

  ### Returns

  * `{:ok, color}` or `:error` for unknown labels.

  ### Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6")
      iex> {:ok, _} = Color.Palette.ContrastScale.fetch(palette, 500)
      iex> Color.Palette.ContrastScale.fetch(palette, :missing)
      :error

  """
  @spec fetch(t(), stop_label()) :: {:ok, Color.SRGB.t()} | :error
  def fetch(%__MODULE__{stops: stops}, label) do
    Map.fetch(stops, label)
  end

  @doc """
  Returns the list of stop labels in the order they were
  configured.

  ### Arguments

  * `palette` is a `Color.Palette.ContrastScale` struct.

  ### Returns

  * A list of stop labels.

  ### Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6")
      iex> Color.Palette.ContrastScale.labels(palette)
      [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]

  """
  @spec labels(t()) :: [stop_label()]
  def labels(%__MODULE__{options: options}) do
    Keyword.fetch!(options, :stops)
  end

  @doc """
  Emits the palette as a W3C [DTCG](https://www.designtokens.org/tr/2025.10/color/)
  color-token group, with the achieved contrast ratio for each
  stop recorded in `$extensions.color.achieved`.

  ### Arguments

  * `palette` is a `Color.Palette.ContrastScale` struct.

  ### Options

  * `:space` is a space DTCG tokens can
    be written in: `Color.SRGB`, `Color.HSL`, `Color.HSV`,
    `Color.Lab`, `Color.LCHab`, `Color.Oklab`, `Color.Oklch`,
    `Color.AdobeRGB`, `Color.Rec2020` or `Color.XYZ`.
    Default `Color.Oklch`. Any other value raises
    `Color.PaletteError`.

  * `:name` overrides the group name. Defaults to the palette's
    `:name` field, or `"contrast_scale"` if unset.

  ### Returns

  * A map shaped as `%{"<name>" => %{"<label>" => token, ...}}`.

  ### Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6", name: "blue")
      iex> tokens = Color.Palette.ContrastScale.to_tokens(palette)
      iex> tokens["blue"]["500"]["$type"]
      "color"

  """
  @spec to_tokens(t(), keyword()) :: map()
  def to_tokens(%__MODULE__{} = palette, options \\ []) do
    options = Input.options!(options)
    space = Input.token_space!(Keyword.get(options, :space, Color.Oklch))
    name = Keyword.get(options, :name, palette.name || "contrast_scale")

    stop_tokens =
      Enum.into(palette.stops, %{}, fn {label, color} ->
        base = Color.DesignTokens.encode_token(color, space: space)
        achieved = Map.get(palette.achieved, label)
        {to_string(label), put_achieved(base, achieved, palette.metric)}
      end)

    %{name => stop_tokens}
  end

  defp put_achieved(token, nil, _metric) do
    token
  end

  defp put_achieved(token, achieved, metric) do
    ext =
      token
      |> Map.get("$extensions", %{})
      |> Map.put("color", %{"achieved" => achieved, "metric" => Atom.to_string(metric)})

    Map.put(token, "$extensions", ext)
  end

  @doc """
  Returns `true` when every stop in the palette is inside the
  given RGB working space.

  ### Arguments

  * `palette` is a `Color.Palette.ContrastScale` struct.

  * `working_space` is an atom naming an RGB working space, such as
    `:SRGB` or `:P3_D65`. Defaults to `:SRGB`.

  ### Returns

  * `true` when every stop is inside the working space, otherwise
    `false`.

  Raises `Color.PaletteError` when `working_space` is not an RGB
  working space.

  ### Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6")
      iex> Color.Palette.ContrastScale.in_gamut?(palette, :SRGB)
      true

  """
  @spec in_gamut?(t(), Color.Types.working_space()) :: boolean()
  def in_gamut?(%__MODULE__{stops: stops}, working_space \\ :SRGB) do
    working_space = Input.gamut!(working_space)

    Enum.all?(stops, fn {_label, color} ->
      Color.Gamut.in_gamut?(color, working_space)
    end)
  end

  @doc """
  Returns a detailed per-stop gamut report.

  ### Arguments

  * `palette` is a `Color.Palette.ContrastScale` struct.

  * `working_space` is an atom naming an RGB working space, such as
    `:SRGB` or `:P3_D65`. Defaults to `:SRGB`.

  ### Returns

  * A map with `:working_space`, `:in_gamut?` (`true` when every stop
    is inside), `:stops` (a `%{label, color, in_gamut?}` map per
    stop, in label order) and `:out_of_gamut` (the stops outside the
    working space). It has the shape
    `Color.Palette.Tonal.gamut_report/2` returns.

  Raises `Color.PaletteError` when `working_space` is not an RGB
  working space.

  ### Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6")
      iex> %{in_gamut?: true} = Color.Palette.ContrastScale.gamut_report(palette, :SRGB)

  """
  @spec gamut_report(t(), Color.Types.working_space()) :: map()
  def gamut_report(%__MODULE__{} = palette, working_space \\ :SRGB) do
    working_space = Input.gamut!(working_space)

    stops =
      palette
      |> labels()
      |> Enum.map(fn label ->
        color = Map.fetch!(palette.stops, label)
        in_gamut? = Color.Gamut.in_gamut?(color, working_space)
        %{label: label, color: color, in_gamut?: in_gamut?}
      end)

    %{
      working_space: working_space,
      in_gamut?: Enum.all?(stops, & &1.in_gamut?),
      stops: stops,
      out_of_gamut: Enum.reject(stops, & &1.in_gamut?)
    }
  end

  @doc """
  Emits the palette as a block of **CSS custom properties**.

  ### Arguments

  * `palette` is a `Color.Palette.ContrastScale` struct.

  * `options` is a keyword list.

  ### Options

  * `:name` overrides the property prefix. Defaults to the
    palette's `:name` field, or `"color"` if unset.

  * `:selector` is the CSS selector the properties are declared
    on. Defaults to `":root"`.

  ### Returns

  * A binary containing a single CSS rule with one `--name-label`
    property per stop.

  ### Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6", name: "blue")
      iex> css = Color.Palette.ContrastScale.to_css(palette)
      iex> String.contains?(css, "--blue-500:")
      true

  """
  @spec to_css(t(), keyword()) :: binary()
  def to_css(%__MODULE__{} = palette, options \\ []) do
    options = Input.options!(options)
    name = Keyword.get(options, :name, palette.name || "color")
    selector = Keyword.get(options, :selector, ":root")
    labels = labels(palette)

    body =
      Enum.map_join(labels, "", fn label ->
        color = Map.fetch!(palette.stops, label)
        "  --#{name}-#{label}: #{Color.to_hex!(color)};\n"
      end)

    "#{selector} {\n#{body}}\n"
  end

  @doc """
  Emits the palette as a **Tailwind CSS v4 `@theme` block**.

  ### Arguments

  * `palette` is a `Color.Palette.ContrastScale` struct.

  * `options` is a keyword list.

  ### Options

  * `:name` overrides the key name. Defaults to the palette's
    `:name` field, or `"color"` if unset.

  ### Returns

  * A binary containing a `@theme` block with one
    `--color-name-label` property per stop.

  ### Example

      iex> palette = Color.Palette.ContrastScale.new("#3b82f6", name: "blue")
      iex> tw = Color.Palette.ContrastScale.to_tailwind(palette)
      iex> String.contains?(tw, "--color-blue-500:")
      true

  """
  @spec to_tailwind(t(), keyword()) :: binary()
  def to_tailwind(%__MODULE__{} = palette, options \\ []) do
    options = Input.options!(options)
    name = Keyword.get(options, :name, palette.name || "color")
    labels = labels(palette)

    body =
      Enum.map_join(labels, "", fn label ->
        color = Map.fetch!(palette.stops, label)
        "  --color-#{name}-#{label}: #{Color.to_hex!(color)};\n"
      end)

    "@theme {\n#{body}}\n"
  end

  # ---- algorithm ----------------------------------------------------------

  defp stop_hue(hue, pos, true) do
    drift_hue(hue, pos)
  end

  defp stop_hue(hue, _pos, false) do
    hue
  end

  # Bezold-Brücke: H(p) = H_base + 5 · (1 − p). Small drift toward
  # yellow at the light end. Matches the paper's formula exactly.
  defp drift_hue(h, pos) do
    shifted = h + 5.0 * (1.0 - pos)
    wrap_hue(shifted)
  end

  defp wrap_hue(h) when h < 0.0 do
    wrap_hue(h + 360.0)
  end

  defp wrap_hue(h) when h >= 360.0 do
    wrap_hue(h - 360.0)
  end

  defp wrap_hue(h) do
    h
  end

  # The position of a stop `steps` times `apart` from the first one,
  # by its contrast with the background. WCAG contrast is a ratio, so
  # it multiplies with each step, and APCA contrast adds. A contrast
  # the scale cannot reach is the end of the scale.
  defp target(spacing, background, ratio, steps) do
    contrast = target_contrast(spacing.metric, ratio, steps)

    ContrastSpacing.beyond(spacing, ContrastSpacing.position(spacing, background), contrast) ||
      spacing.last
  end

  defp target_contrast(:wcag, ratio, steps) do
    :math.exp(min(:math.log(ratio) * steps, @max_log_contrast))
  end

  defp target_contrast(:apca, ratio, steps) do
    ratio * steps
  end

  # The stop labels, nearest to the seed's contrast first.
  defp nearest_labels(targets, spacing, seed, background) do
    contrast = signed_contrast(spacing, ContrastSpacing.position(spacing, seed), background)

    targets
    |> Enum.sort()
    |> Enum.sort_by(fn {_label, position} ->
      abs(signed_contrast(spacing, position, background) - contrast)
    end)
    |> Enum.map(&elem(&1, 0))
  end

  # The contrast with the background, and for a position on the other
  # side of it, where no stop is aimed, one lower than any stop has.
  defp signed_contrast(spacing, position, background) do
    start = ContrastSpacing.position(spacing, background)
    contrast = ContrastSpacing.contrast(abs(position), abs(start), spacing.metric)

    if position < start do
      -contrast
    else
      contrast
    end
  end

  # The lowest position of a stop, given the colors already chosen. It
  # is measured from the furthest of the stops at least `apart` before
  # it, which the gamut can make another than the last of them.
  defp floor_of(spacing, colors, label, ratio) do
    case ContrastSpacing.partners(spacing, label) do
      [] ->
        spacing.first

      partners ->
        furthest =
          partners
          |> Enum.map(&elem(ContrastSpacing.extent(spacing, Map.fetch!(colors, &1)), 1))
          |> Enum.max()

        ContrastSpacing.beyond(spacing, furthest, ratio) || spacing.last
    end
  end

  # Finds the Oklch lightness that gives a color at `target`, moved
  # into the window. Mapping into the gamut makes luminance jump as the
  # lightness changes, so a narrow window can fall in a jump: then less
  # of the seed's chroma is tried, down to a gray, which has no jumps.
  defp find_stop(spacing, target, {low, high}, color_at) do
    target = max(low, min(target, high))

    candidates =
      Stream.flat_map(@chroma_shares, fn chroma ->
        color_at = &color_at.(&1, chroma)
        Stream.flat_map([:exact, :high, :low], &search(spacing, target, color_at, &1))
      end)

    within? = fn {_position, {lowest, highest}, _color} -> lowest >= low and highest <= high end

    {_position, _extent, color} =
      Enum.find(candidates, within?) || Enum.min_by(candidates, &abs(elem(&1, 0) - target))

    color
  end

  # The colors on either side of `target`, the last one tried first, by
  # the exact position of a color or by the end of its extent that has
  # to stay inside the window.
  defp search(spacing, target, color_at, by) do
    ends = {color_at.(0.0), color_at.(1.0)}
    beyond? = &beyond?(spacing, &1, target, by)

    ends
    |> bisect({0.0, 1.0}, beyond?, color_at, @binary_search_iterations)
    |> Enum.map(&{ContrastSpacing.position(spacing, &1), ContrastSpacing.extent(spacing, &1), &1})
  end

  defp beyond?(spacing, color, target, :exact) do
    ContrastSpacing.position(spacing, color) > target
  end

  defp beyond?(spacing, color, target, :high) do
    {_low, high} = ContrastSpacing.extent(spacing, color)
    high > target
  end

  defp beyond?(spacing, color, target, :low) do
    {low, _high} = ContrastSpacing.extent(spacing, color)
    low >= target
  end

  defp bisect({before, beyond}, {from, to}, beyond?, color_at, iterations) do
    middle = (from + to) / 2
    color = color_at.(middle)

    cond do
      iterations == 0 ->
        [color, before, beyond]

      beyond?.(color) ->
        bisect({before, color}, {from, middle}, beyond?, color_at, iterations - 1)

      true ->
        bisect({color, beyond}, {middle, to}, beyond?, color_at, iterations - 1)
    end
  end

  # The color `depth`, from 0 to 1, of the way along the scale.
  defp color_at(spacing, depth, hue, chroma, gamut) do
    lightness =
      if spacing.direction == 1 do
        depth
      else
        1.0 - depth
      end

    {:ok, mapped} = Color.Gamut.to_gamut(%Color.Oklch{l: lightness, c: chroma, h: hue}, gamut)
    mapped
  end

  defp measure(color, bg, :wcag) do
    Color.Contrast.wcag_ratio(color, bg)
  end

  defp measure(color, bg, :apca) do
    abs(Color.Contrast.apca(color, bg))
  end

  # ---- validation ---------------------------------------------------------

  defp validate_options!(options) do
    validate_keys!(options)

    options =
      options
      |> Keyword.put_new(:stops, @default_stops)
      |> Keyword.put_new(:guarantee, @default_guarantee)
      |> Keyword.put_new(:background, @default_background)
      |> Keyword.put_new(:metric, @default_metric)
      |> Keyword.put_new(:hue_drift, @default_hue_drift)
      |> Keyword.put_new(:gamut, @default_gamut)

    validate_stops!(Keyword.fetch!(options, :stops))
    validate_guarantee!(Keyword.fetch!(options, :guarantee))
    validate_metric!(Keyword.fetch!(options, :metric))
    Input.boolean!(Keyword.fetch!(options, :hue_drift), :hue_drift)

    options
  end

  defp validate_keys!(options) do
    Enum.each(Keyword.keys(options), fn key ->
      unless key in @valid_keys do
        raise Color.PaletteError,
          reason: :unknown_option,
          detail: "#{inspect(key)} (valid options: #{inspect(@valid_keys)})"
      end
    end)
  end

  defp validate_stops!(stops) do
    cond do
      not is_list(stops) ->
        raise Color.PaletteError,
          reason: :invalid_stops,
          detail: ":stops must be a list"

      Enum.empty?(stops) ->
        raise Color.PaletteError,
          reason: :empty_stops,
          detail: ":stops must contain at least one label"

      not Enum.all?(stops, &is_number/1) ->
        raise Color.PaletteError,
          reason: :invalid_stops,
          detail: ":stops must be a list of numbers for ContrastScale"

      length(Enum.uniq(stops)) != length(stops) ->
        raise Color.PaletteError,
          reason: :duplicate_stops,
          detail: ":stops must not contain duplicates"

      true ->
        :ok
    end
  end

  defp validate_guarantee!({ratio, apart})
       when is_number(ratio) and is_number(apart) and ratio > 1 and apart > 0 do
    :ok
  end

  defp validate_guarantee!(other) do
    raise Color.PaletteError,
      reason: :invalid_guarantee,
      detail:
        ":guarantee must be {ratio, apart} with ratio > 1 and apart > 0, got #{inspect(other)}"
  end

  defp validate_metric!(metric) do
    unless metric in @valid_metrics do
      raise Color.PaletteError,
        reason: :invalid_metric,
        detail: "#{inspect(metric)} (valid: #{inspect(@valid_metrics)})"
    end
  end
end
