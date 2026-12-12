defmodule Color.Mix do
  @moduledoc """
  Color interpolation and gradient generation.

  * `mix/3,4` — linearly interpolate between two colors in a named
    working space. The space matters a lot: mixing red and green in
    sRGB gives muddy brown at `t = 0.5`, while mixing in Oklab gives a
    clean olive. Default is `Color.Oklab`, matching CSS Color 4's
    `color-mix()` recommendation.

  * `gradient/4` — return a list of `n` evenly spaced colors from
    `start` to `stop`, inclusive of both endpoints.

  Both functions accept anything `Color.new/1` accepts and always
  return the mixed color as a `Color.SRGB` struct (so it's ready to
  display). If you need the result in a different space, pipe it
  through `Color.convert/2` afterwards.

  Hue interpolation is handled specially for cylindrical spaces
  (`Color.LCHab`, `Color.LCHuv`, `Color.Oklch`, `Color.HSLuv`,
  `Color.HPLuv`, `Color.HSL`, `Color.HSV`): by default we take the
  **shorter arc** around the hue circle. Pass `hue: :longer`,
  `hue: :increasing` or `hue: :decreasing` to force a different path,
  matching the CSS Color 4 hue-interpolation modes.

  Interpolation follows CSS Color 4 in two further ways. Every
  component but the hue is premultiplied by alpha, so a transparent
  color contributes its opacity and not its color. The hue of an
  achromatic color (white, black or a gray) has no meaning, so it takes
  the other color's hue: mixing white with blue stays blue rather than
  passing through red.

  `Color.Lab`, `Color.LCHab`, `Color.Luv`, `Color.LCHuv` and
  `Color.XYZ` depend on a reference white; both colors are brought to
  D65 before they are interpolated, whatever white they carry.

  """

  @cylindrical [
    Color.LCHab,
    Color.LCHuv,
    Color.Oklch,
    Color.HSLuv,
    Color.HPLuv,
    Color.HSL,
    Color.HSV
  ]

  @interpolation_spaces @cylindrical ++
                          [
                            Color.SRGB,
                            Color.AdobeRGB,
                            Color.XYZ,
                            Color.Lab,
                            Color.Luv,
                            Color.Oklab,
                            Color.IPT,
                            Color.JzAzBz
                          ]

  @white_relative [Color.Lab, Color.LCHab, Color.Luv, Color.LCHuv, Color.XYZ]

  @hue_modes [:shorter, :longer, :increasing, :decreasing]
  @option_keys [:in, :hue]

  @doc """
  Mixes two colors in the given working space.

  ### Arguments

  * `a` is any color accepted by `Color.new/1`.

  * `b` is any color accepted by `Color.new/1`.

  * `t` is the mixing parameter in `[0, 1]`. `0.0` returns `a`,
    `1.0` returns `b`, `0.5` returns the midpoint.

  * `options` is a keyword list.

  ### Options

  * `:in` is the color space module to interpolate in: `Color.Oklab`
    (default), `Color.SRGB`, `Color.AdobeRGB`, `Color.XYZ`,
    `Color.Lab`, `Color.Luv`, `Color.IPT`, `Color.JzAzBz`, or one of
    the cylindrical spaces `Color.Oklch`, `Color.LCHab`,
    `Color.LCHuv`, `Color.HSLuv`, `Color.HPLuv`, `Color.HSL` and
    `Color.HSV`.

  * `:hue` is the hue-interpolation mode for cylindrical spaces:
    `:shorter` (default), `:longer`, `:increasing`, `:decreasing`.

  ### Returns

  * `{:ok, %Color.SRGB{}}`, or

  * `{:error, %Color.InvalidArgumentError{}}` when `t` is not a number
    in `[0, 1]`, an option key is unknown, or an option has a value
    that cannot be used, or

  * `{:error, exception}` when a color cannot be converted.

  ### Examples

      iex> {:ok, mid} = Color.Mix.mix("red", "lime", 0.5)
      iex> hex = Color.SRGB.to_hex(mid) |> String.upcase()
      iex> String.starts_with?(hex, "#")
      true

      iex> {:ok, mid} = Color.Mix.mix("red", "lime", 0.5, in: Color.SRGB)
      iex> Color.SRGB.to_hex(mid) |> String.upcase()
      "#808000"

      iex> {:ok, a} = Color.Mix.mix("red", "blue", 0.0)
      iex> {:ok, b} = Color.Mix.mix("red", "blue", 1.0)
      iex> {Color.SRGB.to_hex(a), Color.SRGB.to_hex(b)}
      {"#ff0000", "#0000ff"}

      iex> {:error, %Color.InvalidArgumentError{argument: :in}} =
      ...>   Color.Mix.mix("red", "blue", 0.5, in: Color.CMYK)

      iex> {:error, %Color.InvalidArgumentError{argument: :t}} =
      ...>   Color.Mix.mix("red", "blue", 2.0)

  """
  @spec mix(Color.input(), Color.input(), number(), keyword()) ::
          {:ok, Color.SRGB.t()} | {:error, Exception.t()}
  def mix(a, b, t, options \\ [])

  def mix(a, b, t, options) when is_number(t) and t >= 0 and t <= 1 do
    with {:ok, space, hue_mode} <- interpolation_options(options),
         {:ok, ca} <- to_space(a, space),
         {:ok, cb} <- to_space(b, space) do
      mixed = interpolate(space, ca, cb, t, hue_mode)
      Color.convert(mixed, Color.SRGB)
    end
  end

  def mix(_a, _b, t, _options) do
    {:error, %Color.InvalidArgumentError{argument: :t, value: t, valid: "a number in [0, 1]"}}
  end

  @doc """
  Generates an evenly-spaced gradient between `start` and `stop`.

  ### Arguments

  * `start` is any color accepted by `Color.new/1`.

  * `stop` is any color accepted by `Color.new/1`.

  * `steps` is the number of colors to return, `≥ 2`. The first
    result is `start` and the last result is `stop`.

  * `options` is a keyword list.

  ### Options

  * Takes the `:in` and `:hue` options of `mix/4`.

  ### Returns

  * `{:ok, [%Color.SRGB{}, ...]}` with `steps` elements, or

  * `{:error, %Color.InvalidArgumentError{}}` when `steps` is not an
    integer of at least 2, an option key is unknown, or an option has
    a value that cannot be used, or

  * `{:error, exception}` when a color cannot be converted.

  ### Examples

      iex> {:ok, colors} = Color.Mix.gradient("black", "white", 3)
      iex> Enum.map(colors, &Color.SRGB.to_hex/1)
      ["#000000", "#636363", "#ffffff"]

      iex> {:ok, colors} = Color.Mix.gradient("red", "blue", 5)
      iex> length(colors)
      5

  """
  @spec gradient(Color.input(), Color.input(), pos_integer(), keyword()) ::
          {:ok, [Color.SRGB.t()]} | {:error, Exception.t()}
  def gradient(start, stop, steps, options \\ [])

  def gradient(start, stop, steps, options) when is_integer(steps) and steps >= 2 do
    with {:ok, space, hue_mode} <- interpolation_options(options),
         {:ok, ca} <- to_space(start, space),
         {:ok, cb} <- to_space(stop, space) do
      colors =
        for i <- 0..(steps - 1) do
          t = i / (steps - 1)
          mixed = interpolate(space, ca, cb, t, hue_mode)
          {:ok, srgb} = Color.convert(mixed, Color.SRGB)
          srgb
        end

      {:ok, colors}
    end
  end

  def gradient(_start, _stop, steps, _options) do
    {:error,
     %Color.InvalidArgumentError{
       argument: :steps,
       value: steps,
       valid: "an integer of at least 2"
     }}
  end

  defp interpolation_options(options) do
    with :ok <- Color.Options.check_keys(options, @option_keys) do
      space = Keyword.get(options, :in, Color.Oklab)
      hue_mode = Keyword.get(options, :hue, :shorter)

      cond do
        space not in @interpolation_spaces ->
          {:error,
           %Color.InvalidArgumentError{argument: :in, value: space, valid: @interpolation_spaces}}

        hue_mode not in @hue_modes ->
          {:error,
           %Color.InvalidArgumentError{argument: :hue, value: hue_mode, valid: @hue_modes}}

        true ->
          {:ok, space, hue_mode}
      end
    end
  end

  # ---- interpolation ---------------------------------------------------------

  # Lab, LCH, Luv and XYZ values depend on the reference white, and
  # `Color.convert/2` keeps the white of its input, so both colors are
  # brought to D65 before they are interpolated.
  defp to_space(color, space) when space in @white_relative do
    with {:ok, xyz} <- Color.convert(color, Color.XYZ),
         {:ok, d65} <- Color.XYZ.adapt(xyz, :D65) do
      space.from_xyz(d65)
    end
  end

  defp to_space(color, space) do
    Color.convert(color, space)
  end

  defp interpolate(space, a, b, t, hue_mode) do
    Color.Interpolation.interpolate(space, a, b, t, hue_mode)
  end
end
