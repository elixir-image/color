defmodule Color.Palette.Contrast do
  @moduledoc """
  A **contrast-targeted** palette — shades of a seed colour chosen
  so each stop hits a specific contrast ratio against a fixed
  background.

  This is the algorithm behind [Adobe Leonardo](https://leonardocolor.io/).
  Unlike `Color.Palette.Tonal`, which produces *visually* even
  lightness steps, this palette produces *contrast-wise* even
  steps. Each stop in the result has the WCAG or APCA contrast
  you asked for against the background you specified, or just more,
  and never less. A contrast that no color has against that
  background is marked `:unreachable`.

  Use it when you need:

  * Component states (resting, hover, active, focus, disabled)
    that all meet a specific contrast requirement.

  * Text shades that pass AA (4.5:1) or AAA (7:1) on a known
    surface, wherever black or white text would.

  * APCA-driven text hierarchies, with `:metric: :apca` and
    targets in the 60–90 Lc range.

  ## Algorithm

  1. Convert the seed to **Oklch**. Keep its hue and chroma.

  2. Take the shades from the background towards black or towards
     white, whichever has more contrast with the background. Every
     stop of a palette is on that side.

  3. For each target, **binary search** over Oklch lightness for the
     first shade, mapped into the gamut with `Color.Gamut`, that
     reaches the target.

  4. If even black or white has less contrast than the target, the
     stop is marked `:unreachable`. Only the background decides
     this: no color reaches 7:1 against `#777777`, whatever the seed.

  ## How close a stop is to its target

  A stop reaches its target both as the color in the palette and as
  the hex value it rounds to, so it is a little past the target, by
  less than 1% in nearly every case. The `:achieved` field has the
  contrast measured.

  * Where mapping into the gamut makes the contrast jump over the
    target, the stop gives up to 20% of its chroma to land closer.

  * With a `:gamut` wider than sRGB the hex value is a different,
    clipped color. As both reach the target, a vivid stop can be a few
    percent past it.

  * A target close to no contrast, below about 1.05:1, can be passed
    by a few percent.

  ## Metrics

  * `:wcag` (default) — WCAG 2.x contrast ratio, via
    `Color.Contrast.wcag_ratio/2`. Targets typically in
    `[1.0, 21.0]`.

  * `:apca` — APCA W3 0.1.9 Lc value, via `Color.Contrast.apca/2`.
    Targets typically in `[15, 108]` (absolute value).

  """

  alias Color.Palette.Input

  @default_wcag_targets [1.25, 1.5, 2.0, 3.0, 4.5, 7.0, 10.0, 15.0]
  @default_apca_targets [15, 30, 45, 60, 75, 90]

  @binary_search_iterations 24

  # The shares of its chroma a stop is tried with when it does not land
  # within `@overshoot` of the target.
  @lower_chroma_shares [0.98, 0.95, 0.9, 0.85, 0.8]
  @overshoot 1.01

  @valid_metrics [:wcag, :apca]
  @valid_keys [:background, :targets, :metric, :gamut, :name]

  defstruct [
    :name,
    :seed,
    :background,
    :metric,
    :stops,
    :options
  ]

  @type stop :: %{
          target: number(),
          achieved: number(),
          color: Color.SRGB.t() | :unreachable
        }

  @type t :: %__MODULE__{
          name: binary() | nil,
          seed: Color.SRGB.t(),
          background: Color.SRGB.t(),
          metric: :wcag | :apca,
          stops: [stop()],
          options: keyword()
        }

  @doc """
  Generates a contrast-targeted palette.

  ### Arguments

  * `seed` is anything accepted by `Color.new/1`. Its hue and
    chroma are preserved; lightness is swept to hit each target.

  ### Options

  * `:background` is the colour to measure contrast against.
    Defaults to `"white"`.

  * `:targets` is a list of target contrast values. Defaults to
    `[1.25, 1.5, 2.0, 3.0, 4.5, 7.0, 10.0, 15.0]` for WCAG or
    `[15, 30, 45, 60, 75, 90]` for APCA.

  * `:metric` is `:wcag` (default) or `:apca`.

  * `:gamut` is the working space to gamut-map each stop into,
    default `:SRGB`.

  * `:name` is an optional string label.

  ### Returns

  * A `Color.Palette.Contrast` struct. Each entry in `:stops` has
    `:target`, `:achieved`, and `:color` fields. `:achieved` is the
    contrast measured, which is never less than the target. `:color`
    is `:unreachable` and `:achieved` is `nil` if not even black or
    white has the requested contrast with the background.

  Raises `Color.PaletteError` for an invalid seed color,
  `:background` or `:gamut`, or an option that is not valid.

  ### Example

      iex> palette = Color.Palette.Contrast.new("#3b82f6", targets: [3.0, 4.5, 7.0])
      iex> length(palette.stops)
      3
      iex> Enum.all?(palette.stops, & &1.achieved >= &1.target)
      true

  """
  @spec new(Color.input(), keyword()) :: t()
  def new(seed, options \\ []) do
    options = Input.options!(options)
    options = validate_options!(options)

    seed_srgb = Input.srgb!(seed, :invalid_seed, "Seed")
    bg_srgb = Input.srgb!(Keyword.fetch!(options, :background), :invalid_background, "Background")
    seed_oklch = Input.oklch!(seed_srgb, :invalid_seed, "Seed")

    metric = Keyword.fetch!(options, :metric)
    gamut = Input.gamut!(Keyword.fetch!(options, :gamut))
    targets = Keyword.fetch!(options, :targets)

    base_h = seed_oklch.h || 0.0
    base_c = seed_oklch.c || 0.0

    stops =
      Enum.map(targets, fn target ->
        find_stop(target, base_h, base_c, bg_srgb, metric, gamut)
      end)

    %__MODULE__{
      name: Keyword.get(options, :name),
      seed: seed_srgb,
      background: bg_srgb,
      metric: metric,
      stops: stops,
      options: options
    }
  end

  @doc """
  Fetches the colour for a given target contrast from a palette.

  If the target was not in the original `:targets` list, or no
  lightness was found that satisfied it, returns `:error`.

  ### Arguments

  * `palette` is a `Color.Palette.Contrast` struct.

  * `target` is the contrast target to look up.

  ### Returns

  * `{:ok, color}` on success, `:error` otherwise.

  ### Example

      iex> palette = Color.Palette.Contrast.new("#3b82f6", targets: [4.5, 7.0])
      iex> {:ok, _color} = Color.Palette.Contrast.fetch(palette, 4.5)
      iex> Color.Palette.Contrast.fetch(palette, 99.0)
      :error

  """
  @spec fetch(t(), number()) :: {:ok, Color.SRGB.t()} | :error
  def fetch(%__MODULE__{stops: stops}, target) do
    case Enum.find(stops, &(&1.target == target)) do
      %{color: %Color.SRGB{} = color} -> {:ok, color}
      _ -> :error
    end
  end

  @doc """
  Returns `true` when every reachable stop in the palette is
  inside the given RGB working space.

  Unreachable stops (`:unreachable` sentinel) are ignored — they
  have no colour to check.

  ### Arguments

  * `palette` is a `Color.Palette.Contrast` struct.

  * `working_space` is an RGB working-space atom. Defaults to
    `:SRGB`.

  ### Returns

  * A boolean.

  Raises `Color.PaletteError` when `working_space` is not an RGB
  working space.

  ### Example

      iex> palette = Color.Palette.Contrast.new("#3b82f6", targets: [4.5, 7.0])
      iex> Color.Palette.Contrast.in_gamut?(palette, :SRGB)
      true

  """
  @spec in_gamut?(t(), Color.Types.working_space()) :: boolean()
  def in_gamut?(%__MODULE__{stops: stops}, working_space \\ :SRGB) do
    working_space = Input.gamut!(working_space)

    Enum.all?(stops, fn
      %{color: :unreachable} -> true
      %{color: color} -> Color.Gamut.in_gamut?(color, working_space)
    end)
  end

  @doc """
  Returns a detailed gamut report on a contrast palette.

  Each reachable stop becomes a `%{target, color, in_gamut?}`
  entry; unreachable stops become `%{target, color: :unreachable}`.

  ### Arguments

  * `palette` is a `Color.Palette.Contrast` struct.

  * `working_space` is an RGB working-space atom. Defaults to
    `:SRGB`.

  ### Returns

  * A map with `:working_space`, `:in_gamut?`, `:stops`, and
    `:out_of_gamut`.

  Raises `Color.PaletteError` when `working_space` is not an RGB
  working space.

  ### Example

      iex> palette = Color.Palette.Contrast.new("#3b82f6", targets: [4.5, 7.0])
      iex> %{in_gamut?: true} = Color.Palette.Contrast.gamut_report(palette, :SRGB)

  """
  @spec gamut_report(t(), Color.Types.working_space()) :: map()
  def gamut_report(%__MODULE__{stops: stops}, working_space \\ :SRGB) do
    working_space = Input.gamut!(working_space)

    entries =
      Enum.map(stops, fn
        %{color: :unreachable} = stop ->
          %{target: stop.target, color: :unreachable, in_gamut?: true}

        %{color: color, target: target} ->
          %{
            target: target,
            color: color,
            in_gamut?: Color.Gamut.in_gamut?(color, working_space)
          }
      end)

    %{
      working_space: working_space,
      in_gamut?: Enum.all?(entries, & &1.in_gamut?),
      stops: entries,
      out_of_gamut: Enum.reject(entries, & &1.in_gamut?)
    }
  end

  @doc """
  Emits the palette as a W3C [Design Tokens Community Group](https://www.designtokens.org/)
  color-token group.

  Each reachable stop becomes a DTCG color token keyed by the
  target contrast value (integer if it rounds to one, otherwise
  decimal). Unreachable stops are emitted as tokens whose
  `$value` is `null` with an `$extensions.color.reason` field
  explaining the exclusion — tools that filter on `$value`
  presence will skip them cleanly.

  ### Arguments

  * `palette` is a `Color.Palette.Contrast` struct.

  ### Options

  * `:space` is a space DTCG tokens can
    be written in: `Color.SRGB`, `Color.HSL`, `Color.HSV`,
    `Color.Lab`, `Color.LCHab`, `Color.Oklab`, `Color.Oklch`,
    `Color.AdobeRGB`, `Color.Rec2020` or `Color.XYZ`.
    Default `Color.Oklch`. Any other value raises
    `Color.PaletteError`.

  * `:name` overrides the group name. Defaults to the palette's
    `:name` field, or `"contrast"` if unset.

  ### Returns

  * A map shaped as `%{"<name>" => %{"<target>" => token, ...}}`.

  ### Example

      iex> palette = Color.Palette.Contrast.new("#3b82f6", targets: [4.5, 7.0])
      iex> tokens = Color.Palette.Contrast.to_tokens(palette)
      iex> tokens["contrast"]["4.5"]["$type"]
      "color"

  """
  @spec to_tokens(t(), keyword()) :: map()
  def to_tokens(%__MODULE__{} = palette, options \\ []) do
    options = Input.options!(options)
    space = Input.token_space!(Keyword.get(options, :space, Color.Oklch))
    name = Keyword.get(options, :name, palette.name || "contrast")

    stop_tokens =
      Enum.into(palette.stops, %{}, fn stop ->
        key = format_target(stop.target)

        token =
          case stop do
            %{color: :unreachable} ->
              %{
                "$type" => "color",
                "$value" => nil,
                "$extensions" => %{
                  "color" => %{
                    "reason" => "unreachable",
                    "target" => stop.target,
                    "detail" => "No color has contrast #{stop.target} against this background"
                  }
                }
              }

            %{color: color, achieved: achieved} ->
              base = Color.DesignTokens.encode_token(color, space: space)
              put_achieved(base, achieved, palette.metric)
          end

        {key, token}
      end)

    %{name => stop_tokens}
  end

  defp format_target(t) when is_integer(t) do
    Integer.to_string(t)
  end

  defp format_target(t) when is_float(t) do
    if t == Float.round(t) do
      Integer.to_string(trunc(t))
    else
      :erlang.float_to_binary(t, [:short])
    end
  end

  defp put_achieved(token, achieved, metric) do
    ext =
      token
      |> Map.get("$extensions", %{})
      |> Map.put("color", %{"achieved" => achieved, "metric" => Atom.to_string(metric)})

    Map.put(token, "$extensions", ext)
  end

  # ---- search -------------------------------------------------------------

  # Shades run from the background towards black or white, whichever
  # has more contrast with it. The stop is the first shade to reach the
  # target, so it is on the target or just past it.
  defp find_stop(target, hue, chroma, background, metric, gamut) do
    side = side(background, metric)
    reached? = &reached?(&1, target, background, metric, side)
    furthest = shade(1.0, hue, 0.0, side, gamut)

    if reached?.(furthest) do
      color =
        nearest_shade(target, chroma, background, metric, fn chroma ->
          shade_at = &shade(&1, hue, chroma, side, gamut)
          bisect({0.0, 1.0}, furthest, reached?, shade_at, @binary_search_iterations)
        end)

      %{target: target, achieved: contrast(color, background, metric), color: color}
    else
      %{target: target, achieved: nil, color: :unreachable}
    end
  end

  # Mapping into the gamut makes contrast jump as the lightness changes,
  # which can put the first shade well past the target. A little less
  # chroma than that shade has needs less mapping, or none, so that is
  # tried when it does.
  defp nearest_shade(target, chroma, background, metric, first_shade) do
    color = first_shade.(chroma)
    near? = &(contrast(&1, background, metric) <= target * @overshoot)

    if near?.(color) do
      color
    else
      {:ok, %Color.Oklch{c: mapped_chroma}} = Color.convert(color, Color.Oklch)

      @lower_chroma_shares
      |> Stream.map(&first_shade.(mapped_chroma * &1))
      |> Enum.find(color, near?)
    end
  end

  defp side(background, metric) do
    if contrast("black", background, metric) >= contrast("white", background, metric) do
      :darker
    else
      :lighter
    end
  end

  # The shade `depth`, from 0 to 1, of the way to black or white.
  defp shade(depth, hue, chroma, side, gamut) do
    lightness =
      if side == :lighter do
        depth
      else
        1.0 - depth
      end

    {:ok, mapped} = Color.Gamut.to_gamut(%Color.Oklch{l: lightness, c: chroma, h: hue}, gamut)
    mapped
  end

  # The target has to be reached by the color and by the hex value it
  # rounds to.
  defp reached?(color, target, background, metric, side) do
    beyond?(color, background, metric, side) and
      contrast(color, background, metric) >= target and
      contrast(Color.to_hex!(color), background, metric) >= target
  end

  defp beyond?(color, background, metric, :darker) do
    Color.Contrast.luminance(color, metric) <= Color.Contrast.luminance(background, metric)
  end

  defp beyond?(color, background, metric, :lighter) do
    Color.Contrast.luminance(color, metric) >= Color.Contrast.luminance(background, metric)
  end

  # `reached` is always a shade that reaches the target.
  defp bisect(_depths, reached, _reached?, _shade_at, 0) do
    reached
  end

  defp bisect({from, to}, reached, reached?, shade_at, iterations) do
    middle = (from + to) / 2
    color = shade_at.(middle)

    if reached?.(color) do
      bisect({from, middle}, color, reached?, shade_at, iterations - 1)
    else
      bisect({middle, to}, reached, reached?, shade_at, iterations - 1)
    end
  end

  # ---- metrics ------------------------------------------------------------

  defp contrast(color, background, :wcag) do
    Color.Contrast.wcag_ratio(color, background)
  end

  defp contrast(color, background, :apca) do
    abs(Color.Contrast.apca(color, background))
  end

  # ---- options validation -------------------------------------------------

  defp validate_options!(options) do
    Enum.each(Keyword.keys(options), fn key ->
      unless key in @valid_keys do
        raise Color.PaletteError,
          reason: :unknown_option,
          detail: "#{inspect(key)} (valid options: #{inspect(@valid_keys)})"
      end
    end)

    metric = Keyword.get(options, :metric, :wcag)

    unless metric in @valid_metrics do
      raise Color.PaletteError,
        reason: :invalid_metric,
        detail: "#{inspect(metric)} (valid metrics: #{inspect(@valid_metrics)})"
    end

    default_targets =
      case metric do
        :wcag -> @default_wcag_targets
        :apca -> @default_apca_targets
      end

    options =
      options
      |> Keyword.put_new(:background, "white")
      |> Keyword.put_new(:targets, default_targets)
      |> Keyword.put_new(:metric, metric)
      |> Keyword.put_new(:gamut, :SRGB)

    targets = Keyword.fetch!(options, :targets)

    cond do
      not is_list(targets) ->
        raise Color.PaletteError,
          reason: :invalid_targets,
          detail: ":targets must be a list"

      Enum.empty?(targets) ->
        raise Color.PaletteError,
          reason: :empty_targets,
          detail: ":targets must contain at least one value"

      Enum.any?(targets, &(not is_number(&1))) ->
        raise Color.PaletteError,
          reason: :invalid_targets,
          detail: ":targets must be a list of numbers"

      true ->
        :ok
    end

    options
  end
end
