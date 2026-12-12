defmodule Color.CSS do
  @moduledoc """
  CSS Color Module Level 4 / 5 parsing and serialisation.

  `parse/1` accepts any of:

  * Hex — `#fff`, `#ffffff`, `#ffff` (RGBA), `#ffffffff` (RRGGBBAA).

  * Named — `red`, `rebeccapurple`, `"Misty Rose"`, `:transparent`.

  * `rgb()` / `rgba()` — `rgb(255 0 0)`, `rgb(255, 0, 0)`,
    `rgb(255 0 0 / 50%)`, `rgba(255 0 0 0.5)`. Both legacy
    comma-separated and modern whitespace forms are accepted.

  * `hsl()` / `hsla()` — `hsl(0 100% 50%)`, `hsl(0deg 100% 50% / .5)`.

  * `hwb()` — `hwb(0 0% 0%)`.

  * `lab()` / `lch()` — `lab(50% 40 30)`, `lch(50% 40 30deg)`.
    The lightness accepts `%` or the raw `L` value; `lab` / `lch`
    use the CIE 1976 `L*a*b*` / `LCHab` definitions with a D50
    reference white as specified by CSS Color 4.

  * `oklab()` / `oklch()` — `oklab(63% 0.2 0.1)`, `oklch(63% 0.2 30)`.

  * `color()` — `color(srgb 1 0 0)`, `color(display-p3 1 0 0)`,
    `color(rec2020 1 0 0)`, `color(prophoto-rgb 1 0 0)`,
    `color(xyz-d65 0.95 1 1.09)`, `color(xyz-d50 ...)`,
    `color(a98-rgb 1 0 0)`, `color(srgb-linear 1 0 0)`. `srgb` returns
    `Color.SRGB` and `a98-rgb` returns `Color.AdobeRGB`. `srgb-linear`,
    `display-p3`, `rec2020` and `prophoto-rgb` return a linear
    `Color.RGB` in the `:SRGB`, `:P3_D65`, `:Rec2020` or `:ProPhoto`
    working space; the last three are gamma-encoded in CSS, so their
    channels are decoded on parse and encoded again by `to_css/2`.

  * `device-cmyk()` *(CSS Color 5)* — `device-cmyk(0% 100% 100% 0%)`,
    `device-cmyk(0 1 1 0 / 50%)`. Returns a `Color.CMYK` struct.

  * `color-mix()` *(CSS Color 5)* —
    `color-mix(in oklch, red 40%, blue)`,
    `color-mix(in lab, red, blue 30%)`. The first argument is
    `in <space>`, any CSS Color 5 interpolation space: `srgb`,
    `srgb-linear`, `display-p3`, `a98-rgb`, `prophoto-rgb`, `rec2020`,
    `lab`, `oklab`, `xyz`, `xyz-d50`, `xyz-d65`, `hsl`, `hwb`, `lch` or
    `oklch`. The remaining two are colors with optional percentages.
    The mixed result is returned in the interpolation space (`hwb` as
    `Color.HSV`).

  * Relative color syntax *(CSS Color 5)* — `rgb(from <color> r g b)`,
    `oklch(from <color> l c calc(h + 30))`, etc. Inside the function
    body the source color's components are bound to identifiers
    (`r`/`g`/`b` for `rgb()`, `h`/`s`/`l` for `hsl()`, `l`/`c`/`h` for
    LCH-style spaces, etc) and `alpha` is always available. Components
    may be referenced bare or wrapped in `calc()`.

  * `none` keyword *(CSS Color 4)* — `rgb(none 0 0)`,
    `oklch(0.7 none 30)`. A channel of `none` is treated as the
    space's neutral default (zero in the relevant unit).

  * `calc()` — `rgb(calc(255 / 2) 0 0)`,
    `lab(calc(50 + 10) 0 0)`. Inside relative-color syntax, calc()
    expressions can reference the captured component identifiers,
    e.g. `oklch(from teal calc(l + 0.1) c h)`.

  `to_css/2` serialises any color struct back to one of these forms.
  The default serialiser choice follows the struct type.

  """

  alias Color.Conversion.Lindbloom
  alias Color.CSS.{Calc, Tokenizer}
  alias Color.ParseError

  # The predefined RGB spaces of `color()`. `srgb` parses to
  # `Color.SRGB` and `a98-rgb` to `Color.AdobeRGB`, both companded
  # structs. `srgb-linear` is linear already. The other three are
  # gamma-encoded in CSS and parse to a linear `Color.RGB` struct in
  # the named working space, so their channels are decoded on parse
  # and encoded again on output.
  @rgb_spaces ["srgb", "srgb-linear", "a98-rgb", "display-p3", "rec2020", "prophoto-rgb"]

  @encoded_rgb_spaces %{
    "display-p3" => :P3_D65,
    "rec2020" => :Rec2020,
    "prophoto-rgb" => :ProPhoto
  }

  # The CSS name of each working space `to_css/2` writes encoded.
  @encoded_rgb_names %{
    P3_D65: "display-p3",
    Rec2020: "rec2020",
    ProPhoto: "prophoto-rgb",
    Adobe: "a98-rgb"
  }

  # The `a98-rgb` transfer function is a pure gamma of 563/256.
  @a98_gamma 563 / 256

  # Below this encoded value the `prophoto-rgb` transfer function is
  # linear with slope 16 (CSS Color 4, section 10.6).
  @prophoto_linear_limit 16 / 512

  @xyz_spaces %{
    "xyz" => :D65,
    "xyz-d65" => :D65,
    "xyz-d50" => :D50
  }

  # Maps the CSS color-mix interpolation-space keyword to how colors
  # are brought into it:
  #
  # * a module is the struct `Color.convert/2` produces.
  #
  # * `{:linear, working_space}` is linear `Color.RGB`.
  #
  # * `{:encoded, working_space}` is `Color.RGB` whose channels are
  #   gamma-encoded for the interpolation and decoded after it.
  #
  # * `{:d50, module}` is CIE Lab or LCH relative to D50, as CSS
  #   defines `lab` and `lch`.
  #
  # * `{:xyz, illuminant}` is `Color.XYZ` relative to that white.
  #
  # * `:hwb` is hue, whiteness and blackness, returned as `Color.HSV`.
  @mix_spaces %{
    "srgb" => Color.SRGB,
    "srgb-linear" => {:linear, :SRGB},
    "display-p3" => {:encoded, :P3_D65},
    "a98-rgb" => Color.AdobeRGB,
    "prophoto-rgb" => {:encoded, :ProPhoto},
    "rec2020" => {:encoded, :Rec2020},
    "lab" => {:d50, Color.Lab},
    "oklab" => Color.Oklab,
    "lch" => {:d50, Color.LCHab},
    "oklch" => Color.Oklch,
    "hsl" => Color.HSL,
    "hwb" => :hwb,
    "xyz" => {:xyz, :D65},
    "xyz-d50" => {:xyz, :D50},
    "xyz-d65" => {:xyz, :D65}
  }

  @compile {:inline, parse_error: 1, parse_error: 2}
  defp parse_error(reason) do
    %ParseError{reason: reason}
  end

  defp parse_error(function, reason) do
    %ParseError{function: function, reason: reason}
  end

  @doc """
  Parses a CSS Color 4 / 5 color string.

  ### Arguments

  * `input` is a string.

  ### Returns

  * `{:ok, struct}` on success.

  * `{:error, reason}` otherwise.

  ### Examples

      iex> {:ok, c} = Color.CSS.parse("rgb(255 0 0)")
      iex> {c.r, c.g, c.b}
      {1.0, 0.0, 0.0}

      iex> {:ok, c} = Color.CSS.parse("rgb(255 0 0 / 50%)")
      iex> c.alpha
      0.5

      iex> {:ok, c} = Color.CSS.parse("hsl(120 100% 50%)")
      iex> c.h
      0.3333333333333333

      iex> {:ok, c} = Color.CSS.parse("lab(50% 40 30)")
      iex> {c.l, c.a, c.b}
      {50.0, 40.0, 30.0}

      iex> {:ok, c} = Color.CSS.parse("oklch(63% 0.2 30)")
      iex> {Float.round(c.l, 2), Float.round(c.c, 2), Float.round(c.h, 2)}
      {0.63, 0.2, 30.0}

      iex> {:ok, c} = Color.CSS.parse("color(display-p3 1 0 0)")
      iex> c.working_space
      :P3_D65

      iex> {:ok, c} = Color.CSS.parse("rgb(none 0 0)")
      iex> {c.r, c.g, c.b}
      {0.0, 0.0, 0.0}

      iex> {:ok, c} = Color.CSS.parse("rgb(calc(255 / 2) 0 0)")
      iex> Float.round(c.r, 4)
      0.5

      iex> {:ok, c} = Color.CSS.parse("device-cmyk(0% 100% 100% 0%)")
      iex> {c.c, c.m, c.y, c.k}
      {0.0, 1.0, 1.0, 0.0}

      iex> {:ok, c} = Color.CSS.parse("color-mix(in oklab, red, blue)")
      iex> c.__struct__
      Color.Oklab

      iex> {:ok, c} = Color.CSS.parse("oklch(from red calc(l + 0.1) c h)")
      iex> c.__struct__
      Color.Oklch

  """
  @spec parse(String.t()) :: {:ok, struct()} | {:error, Exception.t()}
  def parse(input) when is_binary(input) do
    trimmed = String.trim(input)

    cond do
      String.starts_with?(trimmed, "#") ->
        Color.SRGB.parse(trimmed)

      matches =
          Regex.run(
            ~r/^(rgba?|hsla?|hwb|lab|lch|oklab|oklch|color-mix|color|device-cmyk)\s*\((.*)\)\s*$/is,
            trimmed
          ) ->
        [_, function, args] = matches
        parse_function(String.downcase(function), args)

      true ->
        Color.SRGB.parse(trimmed)
    end
  end

  @doc """
  Serialises a color struct as a CSS Color 4 function string.

  ### Arguments

  * `color` is any supported color struct.

  * `options` is a keyword list.

  ### Options

  * `:as` — override the default serialiser form. One of `:rgb`,
    `:hex`, `:hsl`, `:lab`, `:lch`, `:oklab`, `:oklch`, `:color`.

  ### Returns

  * A string.

  ### Examples

      iex> Color.CSS.to_css(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0})
      "rgb(255 0 0)"

      iex> Color.CSS.to_css(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.5})
      "rgb(255 0 0 / 0.5)"

      iex> Color.CSS.to_css(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0}, as: :hex)
      "#ff0000"

      iex> Color.CSS.to_css(%Color.Oklch{l: 0.63, c: 0.2, h: 30.0})
      "oklch(63% 0.2 30)"

      iex> Color.CSS.to_css(%Color.Lab{l: 50.0, a: 40.0, b: 30.0, illuminant: :D50})
      "lab(50% 40 30)"

      iex> {:ok, p3} = Color.CSS.parse("color(display-p3 0.5 0.5 0.5)")
      iex> Color.CSS.to_css(p3)
      "color(display-p3 0.5 0.5 0.5)"

      iex> Color.CSS.to_css(%Color.CMYK{c: 0.0, m: 1.0, y: 1.0, k: 0.0})
      "device-cmyk(0% 100% 100% 0%)"

  """
  @spec to_css(struct(), keyword()) :: String.t()
  def to_css(color, options \\ [])

  def to_css(%Color.SRGB{} = c, options) do
    case Keyword.get(options, :as, :rgb) do
      :rgb ->
        srgb_rgb(c)

      :hex ->
        Color.SRGB.to_hex(c)

      :color ->
        "color(srgb #{trim(c.r)} #{trim(c.g)} #{trim(c.b)}#{alpha_part(c.alpha)})"

      other ->
        raise %Color.ParseError{
          function: "to_css",
          reason: "unsupported :as #{inspect(other)} for SRGB"
        }
    end
  end

  def to_css(%Color.HSL{} = c, _options) do
    "hsl(#{trim(c.h * 360)} #{trim(c.s * 100)}% #{trim(c.l * 100)}%#{alpha_part(c.alpha)})"
  end

  def to_css(%Color.Lab{illuminant: :D50, observer_angle: 2} = c, _options) do
    "lab(#{trim(c.l)}% #{trim(c.a)} #{trim(c.b)}#{alpha_part(c.alpha)})"
  end

  def to_css(%Color.Lab{} = c, options) do
    case convert_d50(c, Color.Lab) do
      {:ok, d50} -> to_css(d50, options)
      {:error, exception} -> raise exception
    end
  end

  def to_css(%Color.LCHab{illuminant: :D50, observer_angle: 2} = c, _options) do
    "lch(#{trim(c.l)}% #{trim(c.c)} #{trim(c.h)}#{alpha_part(c.alpha)})"
  end

  def to_css(%Color.LCHab{} = c, options) do
    case convert_d50(c, Color.LCHab) do
      {:ok, d50} -> to_css(d50, options)
      {:error, exception} -> raise exception
    end
  end

  def to_css(%Color.Oklab{} = c, _options) do
    "oklab(#{trim(c.l * 100)}% #{trim(c.a)} #{trim(c.b)}#{alpha_part(c.alpha)})"
  end

  def to_css(%Color.Oklch{} = c, _options) do
    "oklch(#{trim(c.l * 100)}% #{trim(c.c)} #{trim(c.h)}#{alpha_part(c.alpha)})"
  end

  def to_css(%Color.XYZ{illuminant: :D50, observer_angle: 2} = c, _options) do
    xyz_css("xyz-d50", c)
  end

  def to_css(%Color.XYZ{illuminant: illuminant, observer_angle: angle} = c, _options)
      when illuminant in [nil, :D65] and angle in [nil, 2] do
    xyz_css("xyz-d65", c)
  end

  def to_css(%Color.XYZ{} = c, options) do
    case Color.XYZ.adapt(c, :D65) do
      {:ok, d65} -> to_css(d65, options)
      {:error, exception} -> raise exception
    end
  end

  def to_css(%Color.AdobeRGB{} = c, _options) do
    rgb_css("a98-rgb", c)
  end

  def to_css(%Color.Rec2020{} = c, _options) do
    rgb_css("rec2020", c)
  end

  def to_css(%Color.RGB{working_space: :SRGB} = c, _options) do
    rgb_css("srgb-linear", c)
  end

  def to_css(%Color.RGB{working_space: space} = c, _options)
      when is_map_key(@encoded_rgb_names, space) do
    rgb_css(Map.fetch!(@encoded_rgb_names, space), encode_rgb(c))
  end

  def to_css(%Color.RGB{} = c, options) do
    case Color.RGB.to_xyz(c) do
      {:ok, xyz} -> to_css(xyz, options)
      {:error, exception} -> raise exception
    end
  end

  def to_css(%Color.CMYK{} = c, _options) do
    "device-cmyk(#{trim(c.c * 100)}% #{trim(c.m * 100)}% #{trim(c.y * 100)}% #{trim(c.k * 100)}%#{alpha_part(c.alpha)})"
  end

  def to_css(color, options) do
    case Color.convert(color, Color.SRGB) do
      {:ok, srgb} -> to_css(srgb, options)
      _ -> raise %Color.UnsupportedTargetError{target: color}
    end
  end

  # ---- parse_function ------------------------------------------------------

  defp parse_function("color-mix", args) do
    parse_color_mix(args)
  end

  defp parse_function("device-cmyk", args) do
    parse_device_cmyk(args)
  end

  defp parse_function(name, args) do
    # Tokenize the arg list, then split off `from <color>` (relative
    # color syntax) before splitting alpha.
    with {:ok, tokens} <- Tokenizer.tokenize(args),
         {:ok, bindings, tokens} <- maybe_extract_from(name, tokens),
         {:ok, components, alpha} <- split_alpha(tokens) do
      parse_components(name, components, alpha, bindings)
    end
  end

  defp parse_components(name, components, alpha, bindings) when name in ["rgb", "rgba"] do
    parse_rgb(components, alpha, bindings)
  end

  defp parse_components(name, components, alpha, bindings) when name in ["hsl", "hsla"] do
    parse_hsl(components, alpha, bindings)
  end

  defp parse_components("hwb", components, alpha, bindings) do
    parse_hwb(components, alpha, bindings)
  end

  defp parse_components("lab", components, alpha, bindings) do
    parse_lab(components, alpha, bindings)
  end

  defp parse_components("lch", components, alpha, bindings) do
    parse_lch(components, alpha, bindings)
  end

  defp parse_components("oklab", components, alpha, bindings) do
    parse_oklab(components, alpha, bindings)
  end

  defp parse_components("oklch", components, alpha, bindings) do
    parse_oklch(components, alpha, bindings)
  end

  defp parse_components("color", components, alpha, bindings) do
    parse_color(components, alpha, bindings)
  end

  # ---- relative color syntax ----------------------------------------------

  # Source-color component bindings live in a small map keyed by the
  # identifier the spec assigns for each color function. The map also
  # carries `"alpha"` so `alpha` can be referenced inside calc().
  #
  # The tokenizer has already grouped a function call into a single
  # token, so the source color after `from` is one token (a function
  # call, named color or hex).
  # In `color(from <color> <space> …)` the channels are bound in the
  # space named after the source color, so the bindings wait for it.
  defp maybe_extract_from("color", [{:ident, "from"} | rest]) do
    with {:ok, color, remaining_tokens} <- extract_source_color(rest),
         {:ok, bindings} <- color_function_bindings(remaining_tokens, color) do
      {:ok, bindings, remaining_tokens}
    end
  end

  defp maybe_extract_from(name, [{:ident, "from"} | rest]) do
    with {:ok, color, remaining_tokens} <- extract_source_color(rest),
         {:ok, bindings} <- bindings_for(name, color) do
      {:ok, bindings, remaining_tokens}
    end
  end

  defp maybe_extract_from(_name, tokens) do
    {:ok, nil, tokens}
  end

  # The source color is the next token (a function call, hex, or
  # named color). For multi-word names like `"misty rose"` the
  # tokenizer would split them, but CSS Color 5 only allows a single
  # <color> production here, and the spec's grammar treats it as one
  # token, so we accept exactly one.
  defp extract_source_color([token | rest]) do
    text = stringify_token(token)

    case parse(text) do
      {:ok, color} -> {:ok, color, rest}
      {:error, _} = err -> err
    end
  end

  defp extract_source_color([]) do
    {:error, parse_error("Relative color syntax: missing source color after `from`")}
  end

  defp stringify_token({:ident, s}) do
    s
  end

  defp stringify_token({:number, n}) do
    to_string(n)
  end

  defp stringify_token({:percent, p}) do
    "#{p}%"
  end

  defp stringify_token({:hex, s}) do
    "#" <> s
  end

  defp stringify_token({:func, name, body}) do
    "#{name}(#{body})"
  end

  defp stringify_token({:slash}) do
    "/"
  end

  # Build a binding map from a parsed source color, converted to the
  # space named by the *target* function.
  defp bindings_for("rgb", color) do
    rgb_bindings(color)
  end

  defp bindings_for("rgba", color) do
    rgb_bindings(color)
  end

  defp bindings_for("hsl", color) do
    hsl_bindings(color)
  end

  defp bindings_for("hsla", color) do
    hsl_bindings(color)
  end

  defp bindings_for("hwb", color) do
    hwb_bindings(color)
  end

  defp bindings_for("lab", color) do
    lab_bindings(color, Color.Lab)
  end

  defp bindings_for("lch", color) do
    lch_bindings(color, Color.LCHab)
  end

  defp bindings_for("oklab", color) do
    lab_bindings(color, Color.Oklab)
  end

  defp bindings_for("oklch", color) do
    lch_bindings(color, Color.Oklch)
  end

  defp color_function_bindings([{:ident, space} | _rest], color) do
    space = String.downcase(space)

    cond do
      space in @rgb_spaces ->
        rgb_space_bindings(space, color)

      Map.has_key?(@xyz_spaces, space) ->
        xyz_bindings(color, Map.fetch!(@xyz_spaces, space))

      true ->
        {:error, parse_error("color", "unknown space #{inspect(space)}")}
    end
  end

  defp color_function_bindings(_tokens, _color) do
    {:error, parse_error("color", "expects a color space identifier after the source color")}
  end

  defp rgb_space_bindings(space, color) do
    with {:ok, rgb} <- to_rgb_space(space, color) do
      {:ok, %{"r" => rgb.r, "g" => rgb.g, "b" => rgb.b, "alpha" => rgb.alpha || 1.0}}
    end
  end

  # Converts a color to the struct `color(<space> …)` parses to, with
  # the channels as CSS writes them (encoded where CSS encodes them).
  defp to_rgb_space("srgb", color) do
    Color.convert(color, Color.SRGB)
  end

  defp to_rgb_space("srgb-linear", color) do
    Color.convert(color, Color.RGB, working_space: :SRGB)
  end

  defp to_rgb_space("a98-rgb", color) do
    Color.convert(color, Color.AdobeRGB)
  end

  defp to_rgb_space(space, color) do
    working_space = Map.fetch!(@encoded_rgb_spaces, space)

    with {:ok, rgb} <- Color.convert(color, Color.RGB, working_space: working_space) do
      {:ok, encode_rgb(rgb)}
    end
  end

  defp xyz_bindings(color, illuminant) do
    with {:ok, xyz} <- convert_xyz(color, illuminant) do
      {:ok, %{"x" => xyz.x, "y" => xyz.y, "z" => xyz.z, "alpha" => xyz.alpha || 1.0}}
    end
  end

  defp rgb_bindings(color) do
    with {:ok, %Color.SRGB{r: r, g: g, b: b, alpha: a}} <- Color.convert(color, Color.SRGB) do
      {:ok, %{"r" => r * 255, "g" => g * 255, "b" => b * 255, "alpha" => a || 1.0}}
    end
  end

  defp hsl_bindings(color) do
    with {:ok, %Color.HSL{h: h, s: s, l: l, alpha: a}} <- Color.convert(color, Color.HSL) do
      {:ok, %{"h" => h * 360, "s" => s * 100, "l" => l * 100, "alpha" => a || 1.0}}
    end
  end

  defp hwb_bindings(color) do
    # CSS HWB derives whiteness/blackness from HSV: w = (1 - s) * v,
    # b = 1 - v. We use HSV directly since the library exposes it.
    with {:ok, %Color.HSV{h: h, s: s, v: v, alpha: a}} <- Color.convert(color, Color.HSV) do
      w = (1 - s) * v
      bk = 1 - v
      {:ok, %{"h" => h * 360, "w" => w * 100, "b" => bk * 100, "alpha" => a || 1.0}}
    end
  end

  defp lab_bindings(color, Color.Lab) do
    with {:ok, %Color.Lab{l: l, a: a, b: b, alpha: alpha}} <- convert_d50(color, Color.Lab) do
      {:ok, %{"l" => l, "a" => a, "b" => b, "alpha" => alpha || 1.0}}
    end
  end

  defp lab_bindings(color, Color.Oklab) do
    with {:ok, %Color.Oklab{l: l, a: a, b: b, alpha: alpha}} <- Color.convert(color, Color.Oklab) do
      {:ok, %{"l" => l, "a" => a, "b" => b, "alpha" => alpha || 1.0}}
    end
  end

  defp lch_bindings(color, Color.LCHab) do
    with {:ok, %Color.LCHab{l: l, c: c, h: h, alpha: alpha}} <-
           convert_d50(color, Color.LCHab) do
      {:ok, %{"l" => l, "c" => c, "h" => h, "alpha" => alpha || 1.0}}
    end
  end

  defp lch_bindings(color, Color.Oklch) do
    with {:ok, %Color.Oklch{l: l, c: c, h: h, alpha: alpha}} <- Color.convert(color, Color.Oklch) do
      {:ok, %{"l" => l, "c" => c, "h" => h, "alpha" => alpha || 1.0}}
    end
  end

  # ---- alpha + component splitting ----------------------------------------

  # Split a token list into `{components, alpha}` pairs. Alpha is
  # introduced either by a `/` token (modern syntax) or by a fourth
  # comma-separated value (legacy rgba/hsla form, handled by the
  # individual parsers below).
  defp split_alpha(tokens) do
    case Enum.find_index(tokens, &match?({:slash}, &1)) do
      nil ->
        {:ok, tokens, nil}

      idx ->
        {components, [_slash | rest]} = Enum.split(tokens, idx)

        case rest do
          [alpha_token] -> {:ok, components, alpha_token}
          _ -> {:error, parse_error("Expected a single alpha value after `/`")}
        end
    end
  end

  # ---- rgb / rgba ----------------------------------------------------------

  defp parse_rgb([r, g, b], alpha, bindings) do
    with {:ok, rf} <- resolve_rgb_channel(r, bindings),
         {:ok, gf} <- resolve_rgb_channel(g, bindings),
         {:ok, bf} <- resolve_rgb_channel(b, bindings),
         {:ok, a} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.SRGB{r: rf, g: gf, b: bf, alpha: a}}
    end
  end

  defp parse_rgb([r, g, b, a], nil, bindings) do
    parse_rgb([r, g, b], a, bindings)
  end

  defp parse_rgb(parts, _, _) do
    {:error, parse_error("rgb", "expects 3 components, got #{length(parts)}")}
  end

  defp resolve_rgb_channel(:none, _) do
    {:ok, 0.0}
  end

  defp resolve_rgb_channel(token, bindings) do
    case eval_component(token, bindings, 255) do
      {:ok, {:number, n}} -> {:ok, n / 255}
      {:ok, {:percent, p}} -> {:ok, p / 100}
      {:error, _} = err -> err
    end
  end

  # ---- hsl / hsla ---------------------------------------------------------

  defp parse_hsl([h, s, l], alpha, bindings) do
    with {:ok, hf} <- resolve_hue(h, bindings),
         {:ok, sf} <- resolve_percent(s, bindings, "HSL saturation"),
         {:ok, lf} <- resolve_percent(l, bindings, "HSL lightness"),
         {:ok, a} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.HSL{h: hf / 360, s: sf / 100, l: lf / 100, alpha: a}}
    end
  end

  defp parse_hsl([h, s, l, a], nil, bindings) do
    parse_hsl([h, s, l], a, bindings)
  end

  defp parse_hsl(parts, _, _) do
    {:error, parse_error("hsl", "expects 3 components, got #{length(parts)}")}
  end

  # ---- hwb -----------------------------------------------------------------

  defp parse_hwb([h, w, b], alpha, bindings) do
    with {:ok, hf} <- resolve_hue(h, bindings),
         {:ok, wf} <- resolve_percent(w, bindings, "HWB whiteness"),
         {:ok, bf} <- resolve_percent(b, bindings, "HWB blackness"),
         {:ok, a} <- resolve_alpha(alpha, bindings) do
      wf = wf / 100
      bf = bf / 100

      if wf + bf >= 1 do
        grey = wf / (wf + bf)
        {:ok, %Color.SRGB{r: grey, g: grey, b: grey, alpha: a}}
      else
        {:ok, hsl} = Color.HSL.to_srgb(%Color.HSL{h: hf / 360, s: 1.0, l: 0.5})
        r = hsl.r * (1 - wf - bf) + wf
        g = hsl.g * (1 - wf - bf) + wf
        b = hsl.b * (1 - wf - bf) + wf
        {:ok, %Color.SRGB{r: r, g: g, b: b, alpha: a}}
      end
    end
  end

  defp parse_hwb(parts, _, _) do
    {:error, parse_error("hwb", "expects 3 components, got #{length(parts)}")}
  end

  # ---- lab / lch -----------------------------------------------------------

  defp parse_lab([l, a, b], alpha, bindings) do
    with {:ok, lf} <- resolve_percent_or_number(l, bindings, 100),
         {:ok, af} <- resolve_number(a, bindings),
         {:ok, bf} <- resolve_number(b, bindings),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.Lab{l: lf, a: af, b: bf, alpha: alpha_val, illuminant: :D50}}
    end
  end

  defp parse_lab(parts, _, _) do
    {:error, parse_error("lab", "expects 3 components, got #{length(parts)}")}
  end

  defp parse_lch([l, c, h], alpha, bindings) do
    with {:ok, lf} <- resolve_percent_or_number(l, bindings, 100),
         {:ok, cf} <- resolve_number(c, bindings),
         {:ok, hf} <- resolve_hue(h, bindings),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.LCHab{l: lf, c: cf, h: hf, alpha: alpha_val, illuminant: :D50}}
    end
  end

  defp parse_lch(parts, _, _) do
    {:error, parse_error("lch", "expects 3 components, got #{length(parts)}")}
  end

  # ---- oklab / oklch -------------------------------------------------------

  defp parse_oklab([l, a, b], alpha, bindings) do
    with {:ok, lf} <- resolve_percent_or_number(l, bindings, 1),
         {:ok, af} <- resolve_number(a, bindings),
         {:ok, bf} <- resolve_number(b, bindings),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.Oklab{l: lf, a: af, b: bf, alpha: alpha_val}}
    end
  end

  defp parse_oklab(parts, _, _) do
    {:error, parse_error("oklab", "expects 3 components, got #{length(parts)}")}
  end

  defp parse_oklch([l, c, h], alpha, bindings) do
    with {:ok, lf} <- resolve_percent_or_number(l, bindings, 1),
         {:ok, cf} <- resolve_number(c, bindings),
         {:ok, hf} <- resolve_hue(h, bindings),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.Oklch{l: lf, c: cf, h: hf, alpha: alpha_val}}
    end
  end

  defp parse_oklch(parts, _, _) do
    {:error, parse_error("oklch", "expects 3 components, got #{length(parts)}")}
  end

  # ---- color() -------------------------------------------------------------

  defp parse_color([{:ident, space} | rest], alpha, bindings) do
    space = String.downcase(space)

    cond do
      space in @rgb_spaces ->
        parse_color_rgb(space, rest, alpha, bindings)

      Map.has_key?(@xyz_spaces, space) ->
        parse_color_xyz(space, rest, alpha, bindings)

      true ->
        {:error, parse_error("color", "unknown space #{inspect(space)}")}
    end
  end

  defp parse_color([], _, _) do
    {:error, parse_error("color", "expects a color space and 3 values")}
  end

  defp parse_color(_, _, _) do
    {:error, parse_error("color", "expects a color space identifier first")}
  end

  defp parse_color_rgb(space, [r, g, b], alpha, bindings) do
    with {:ok, rf} <- resolve_number(r, bindings),
         {:ok, gf} <- resolve_number(g, bindings),
         {:ok, bf} <- resolve_number(b, bindings),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok, rgb_struct(space, rf, gf, bf, alpha_val)}
    end
  end

  defp parse_color_rgb(_space, parts, _, _) do
    {:error, parse_error("color", "expects 3 channel values, got #{length(parts)}")}
  end

  defp rgb_struct("srgb", r, g, b, alpha) do
    %Color.SRGB{r: r, g: g, b: b, alpha: alpha}
  end

  defp rgb_struct("srgb-linear", r, g, b, alpha) do
    %Color.RGB{r: r, g: g, b: b, alpha: alpha, working_space: :SRGB}
  end

  defp rgb_struct("a98-rgb", r, g, b, alpha) do
    %Color.AdobeRGB{r: r, g: g, b: b, alpha: alpha}
  end

  defp rgb_struct(space, r, g, b, alpha) do
    working_space = Map.fetch!(@encoded_rgb_spaces, space)
    encoded = %Color.RGB{r: r, g: g, b: b, alpha: alpha, working_space: working_space}
    decode_rgb(encoded)
  end

  # Applies (`encode_rgb/1`) or removes (`decode_rgb/1`) the transfer
  # function of a working space that CSS writes gamma-encoded.
  defp encode_rgb(%Color.RGB{working_space: space} = rgb) do
    %{rgb | r: encode(space, rgb.r), g: encode(space, rgb.g), b: encode(space, rgb.b)}
  end

  defp decode_rgb(%Color.RGB{working_space: space} = rgb) do
    %{rgb | r: decode(space, rgb.r), g: decode(space, rgb.g), b: decode(space, rgb.b)}
  end

  # CSS extends each transfer function to negative values by
  # mirroring it, so out-of-gamut channels round-trip.
  defp encode(space, value) when value < 0 do
    -encode(space, -value)
  end

  defp encode(:P3_D65, value) do
    Lindbloom.srgb_compand(value)
  end

  defp encode(:Rec2020, value) do
    Lindbloom.rec2020_compand(value)
  end

  defp encode(:ProPhoto, value) when value < @prophoto_linear_limit / 16 do
    value * 16
  end

  defp encode(:ProPhoto, value) do
    :math.pow(value, 1 / 1.8)
  end

  defp encode(:Adobe, value) do
    :math.pow(value, 1 / @a98_gamma)
  end

  defp decode(space, value) when value < 0 do
    -decode(space, -value)
  end

  defp decode(:P3_D65, value) do
    Lindbloom.srgb_inverse_compand(value)
  end

  defp decode(:Rec2020, value) do
    Lindbloom.rec2020_inverse_compand(value)
  end

  defp decode(:ProPhoto, value) when value < @prophoto_linear_limit do
    value / 16
  end

  defp decode(:ProPhoto, value) do
    :math.pow(value, 1.8)
  end

  defp parse_color_xyz(space, [x, y, z], alpha, bindings) do
    with {:ok, xf} <- resolve_number(x, bindings),
         {:ok, yf} <- resolve_number(y, bindings),
         {:ok, zf} <- resolve_number(z, bindings),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      illuminant = Map.fetch!(@xyz_spaces, space)

      {:ok,
       %Color.XYZ{
         x: xf,
         y: yf,
         z: zf,
         alpha: alpha_val,
         illuminant: illuminant,
         observer_angle: 2
       }}
    end
  end

  defp parse_color_xyz(_space, parts, _, _) do
    {:error, parse_error("color", "xyz expects 3 values, got #{length(parts)}")}
  end

  # ---- device-cmyk() -------------------------------------------------------

  defp parse_device_cmyk(args) do
    with {:ok, tokens} <- Tokenizer.tokenize(args),
         {:ok, components, alpha} <- split_alpha(tokens) do
      cmyk_from_components(components, alpha)
    end
  end

  defp cmyk_from_components([c, m, y, k], alpha) do
    with {:ok, cf} <- resolve_unit(c, nil, "device-cmyk channel"),
         {:ok, mf} <- resolve_unit(m, nil, "device-cmyk channel"),
         {:ok, yf} <- resolve_unit(y, nil, "device-cmyk channel"),
         {:ok, kf} <- resolve_unit(k, nil, "device-cmyk channel"),
         {:ok, alpha_val} <- resolve_alpha(alpha, nil) do
      {:ok, %Color.CMYK{c: cf, m: mf, y: yf, k: kf, alpha: alpha_val}}
    end
  end

  defp cmyk_from_components(components, _alpha) do
    {:error, parse_error("device-cmyk", "expects 4 components, got #{length(components)}")}
  end

  # ---- color-mix() --------------------------------------------------------

  # color-mix(in <space> [<hue-mode>], <color> [<percent>], <color> [<percent>])
  defp parse_color_mix(args) do
    with {:ok, segments} <- split_top_level_commas(args) do
      color_mix_from_segments(segments)
    end
  end

  defp color_mix_from_segments([method, c1, c2]) do
    with {:ok, {space_module, hue_mode}} <- parse_mix_method(method),
         {:ok, color1, p1} <- parse_mix_color(c1),
         {:ok, color2, p2} <- parse_mix_color(c2) do
      do_color_mix(space_module, hue_mode, color1, p1, color2, p2)
    end
  end

  defp color_mix_from_segments(segments) do
    {:error,
     parse_error(
       "color-mix",
       "expects 3 comma-separated arguments (method, color, color); got #{length(segments)}"
     )}
  end

  defp parse_mix_method(text) do
    with {:ok, tokens} <- Tokenizer.tokenize(text) do
      mix_method_from_tokens(tokens)
    end
  end

  defp mix_method_from_tokens([{:ident, "in"}, {:ident, space} | rest]) do
    space = String.downcase(space)

    case Map.fetch(@mix_spaces, space) do
      {:ok, module} ->
        {:ok, {module, parse_hue_mode(rest)}}

      :error ->
        {:error, parse_error("color-mix", "unknown interpolation space #{inspect(space)}")}
    end
  end

  defp mix_method_from_tokens(_tokens) do
    {:error, parse_error("color-mix", "first argument must be `in <space>`")}
  end

  defp parse_hue_mode([]) do
    :shorter
  end

  defp parse_hue_mode([{:ident, "shorter"}, {:ident, "hue"}]) do
    :shorter
  end

  defp parse_hue_mode([{:ident, "longer"}, {:ident, "hue"}]) do
    :longer
  end

  defp parse_hue_mode([{:ident, "increasing"}, {:ident, "hue"}]) do
    :increasing
  end

  defp parse_hue_mode([{:ident, "decreasing"}, {:ident, "hue"}]) do
    :decreasing
  end

  defp parse_hue_mode(_) do
    :shorter
  end

  defp parse_mix_color(text) do
    with {:ok, tokens} <- Tokenizer.tokenize(text) do
      {color_tokens, percent} = split_mix_percent(tokens)
      color_text = Enum.map_join(color_tokens, " ", &stringify_token/1)

      with {:ok, color} <- parse(color_text) do
        {:ok, color, percent}
      end
    end
  end

  # The percentage, if present, is the last token (a `{:percent, n}`).
  defp split_mix_percent(tokens) do
    case List.last(tokens) do
      {:percent, p} -> {Enum.drop(tokens, -1), p / 100}
      _other -> {tokens, nil}
    end
  end

  defp do_color_mix(space, hue_mode, color1, p1, color2, p2) do
    {t, scale} = mix_t(p1, p2)

    with {:ok, ca} <- to_mix_space(space, color1),
         {:ok, cb} <- to_mix_space(space, color2) do
      mixed =
        space
        |> lerp_kind()
        |> lerp_struct(ca, cb, t, hue_mode)
        |> from_mix_space(space)
        |> maybe_scale_alpha(scale)

      {:ok, mixed}
    end
  end

  defp to_mix_space({:linear, working_space}, color) do
    Color.convert(color, Color.RGB, working_space: working_space)
  end

  defp to_mix_space({:encoded, working_space}, color) do
    with {:ok, rgb} <- Color.convert(color, Color.RGB, working_space: working_space) do
      {:ok, encode_rgb(rgb)}
    end
  end

  defp to_mix_space({:d50, module}, color) do
    convert_d50(color, module)
  end

  defp to_mix_space({:xyz, illuminant}, color) do
    convert_xyz(color, illuminant)
  end

  defp to_mix_space(:hwb, color) do
    with {:ok, %Color.HSV{h: h, s: s, v: v, alpha: alpha}} <- Color.convert(color, Color.HSV) do
      {:ok, {:hwb, h * 360, (1 - s) * v, 1 - v, alpha}}
    end
  end

  defp to_mix_space(module, color) do
    Color.convert(color, module)
  end

  defp lerp_kind({kind, _working_space}) when kind in [:linear, :encoded] do
    Color.RGB
  end

  defp lerp_kind({:d50, module}) do
    module
  end

  defp lerp_kind({:xyz, _illuminant}) do
    Color.XYZ
  end

  defp lerp_kind(kind) do
    kind
  end

  defp from_mix_space(%Color.RGB{} = rgb, {:encoded, _working_space}) do
    decode_rgb(rgb)
  end

  # CSS normalises a whiteness and blackness that sum past 100% to the
  # gray they describe before converting HWB to RGB.
  defp from_mix_space({:hwb, h, w, b, alpha}, :hwb) when w + b >= 1 do
    %Color.HSV{h: h / 360, s: 0.0, v: w / (w + b), alpha: alpha}
  end

  defp from_mix_space({:hwb, h, w, b, alpha}, :hwb) do
    v = 1 - b
    %Color.HSV{h: h / 360, s: 1 - w / v, v: v, alpha: alpha}
  end

  defp from_mix_space(color, _space) do
    color
  end

  defp maybe_scale_alpha(color, scale) when scale == 1.0 do
    color
  end

  defp maybe_scale_alpha(color, scale) do
    scale_alpha(color, scale)
  end

  # CSS Color 5 percentage normalisation:
  # * If both percentages are missing, t = 0.5, scale = 1.0.
  # * If only one is given (p1), t = 1 - p1, scale = 1.0.
  # * If both are given and they sum to 100%, t = p2.
  # * If both are given and they don't sum to 100%, t = p2 / (p1 + p2)
  #   and the result alpha is multiplied by (p1 + p2).
  defp mix_t(nil, nil) do
    {0.5, 1.0}
  end

  defp mix_t(p1, nil) do
    {1.0 - p1, 1.0}
  end

  defp mix_t(nil, p2) do
    {p2, 1.0}
  end

  defp mix_t(p1, p2) do
    sum = p1 + p2

    cond do
      sum == 0 -> {0.5, 0.0}
      abs(sum - 1.0) < 1.0e-9 -> {p2, 1.0}
      true -> {p2 / sum, sum}
    end
  end

  # We re-implement the inner mix step here (rather than calling
  # Color.Mix.mix/4) so that the result stays in the interpolation
  # space — CSS Color 5 says color-mix() returns a color in the
  # interpolation space, while Color.Mix.mix/4 always converts to SRGB
  # at the end.
  defp lerp_struct(Color.SRGB, a, b, t, _) do
    %Color.SRGB{
      r: lerp(a.r, b.r, t),
      g: lerp(a.g, b.g, t),
      b: lerp(a.b, b.b, t),
      alpha: lerp_alpha(a.alpha, b.alpha, t)
    }
  end

  defp lerp_struct(rgb_module, a, b, t, _) when rgb_module in [Color.RGB, Color.AdobeRGB] do
    %{
      a
      | r: lerp(a.r, b.r, t),
        g: lerp(a.g, b.g, t),
        b: lerp(a.b, b.b, t),
        alpha: lerp_alpha(a.alpha, b.alpha, t)
    }
  end

  defp lerp_struct(:hwb, {:hwb, h1, w1, b1, a1}, {:hwb, h2, w2, b2, a2}, t, hue_mode) do
    {:hwb, hue_lerp(h1, h2, t, hue_mode), lerp(w1, w2, t), lerp(b1, b2, t), lerp_alpha(a1, a2, t)}
  end

  defp lerp_struct(Color.Lab, a, b, t, _) do
    %Color.Lab{
      l: lerp(a.l, b.l, t),
      a: lerp(a.a, b.a, t),
      b: lerp(a.b, b.b, t),
      alpha: lerp_alpha(a.alpha, b.alpha, t),
      illuminant: a.illuminant,
      observer_angle: a.observer_angle
    }
  end

  defp lerp_struct(Color.Oklab, a, b, t, _) do
    %Color.Oklab{
      l: lerp(a.l, b.l, t),
      a: lerp(a.a, b.a, t),
      b: lerp(a.b, b.b, t),
      alpha: lerp_alpha(a.alpha, b.alpha, t)
    }
  end

  defp lerp_struct(Color.Oklch, a, b, t, hue_mode) do
    %Color.Oklch{
      l: lerp(a.l, b.l, t),
      c: lerp(a.c, b.c, t),
      h: hue_lerp(a.h, b.h, t, hue_mode),
      alpha: lerp_alpha(a.alpha, b.alpha, t)
    }
  end

  defp lerp_struct(Color.LCHab, a, b, t, hue_mode) do
    %Color.LCHab{
      l: lerp(a.l, b.l, t),
      c: lerp(a.c, b.c, t),
      h: hue_lerp(a.h, b.h, t, hue_mode),
      alpha: lerp_alpha(a.alpha, b.alpha, t),
      illuminant: a.illuminant,
      observer_angle: a.observer_angle
    }
  end

  defp lerp_struct(Color.HSL, a, b, t, hue_mode) do
    %Color.HSL{
      h: hue_lerp(a.h * 360, b.h * 360, t, hue_mode) / 360,
      s: lerp(a.s, b.s, t),
      l: lerp(a.l, b.l, t),
      alpha: lerp_alpha(a.alpha, b.alpha, t)
    }
  end

  defp lerp_struct(Color.XYZ, a, b, t, _) do
    %Color.XYZ{
      x: lerp(a.x, b.x, t),
      y: lerp(a.y, b.y, t),
      z: lerp(a.z, b.z, t),
      alpha: lerp_alpha(a.alpha, b.alpha, t),
      illuminant: a.illuminant,
      observer_angle: a.observer_angle
    }
  end

  defp lerp(a, b, t) do
    a * (1 - t) + b * t
  end

  defp lerp_alpha(nil, nil, _) do
    nil
  end

  defp lerp_alpha(a, nil, t) do
    lerp(a, 1.0, t)
  end

  defp lerp_alpha(nil, b, t) do
    lerp(1.0, b, t)
  end

  defp lerp_alpha(a, b, t) do
    lerp(a, b, t)
  end

  defp hue_lerp(a, b, t, mode) do
    diff =
      case mode do
        :shorter -> shorter_hue_diff(a, b)
        :longer -> longer_hue_diff(a, b)
        :increasing -> increasing_hue_diff(a, b)
        :decreasing -> decreasing_hue_diff(a, b)
      end

    wrap360(a + diff * t)
  end

  defp shorter_hue_diff(a, b) do
    d = fmod(b - a, 360)

    cond do
      d > 180 -> d - 360
      d < -180 -> d + 360
      true -> d
    end
  end

  defp longer_hue_diff(a, b) do
    d = shorter_hue_diff(a, b)

    if d > 0 do
      d - 360
    else
      d + 360
    end
  end

  defp increasing_hue_diff(a, b) do
    fmod(b - a + 360, 360)
  end

  defp decreasing_hue_diff(a, b) do
    -fmod(a - b + 360, 360)
  end

  defp fmod(a, b) do
    a - b * Float.floor(a / b)
  end

  defp wrap360(h) do
    fmod(h + 360.0 * 1000, 360)
  end

  defp scale_alpha(%{alpha: nil} = c, scale) do
    %{c | alpha: scale}
  end

  defp scale_alpha(%{alpha: a} = c, scale) do
    %{c | alpha: a * scale}
  end

  # Split a string on top-level commas (paren depth 0). Used by
  # color-mix() to separate its three arguments.
  defp split_top_level_commas(string) do
    {pieces, current, depth} =
      string
      |> String.to_charlist()
      |> Enum.reduce({[], [], 0}, fn
        ?(, {acc, cur, d} -> {acc, [?( | cur], d + 1}
        ?), {acc, cur, d} when d > 0 -> {acc, [?) | cur], d - 1}
        ?,, {acc, cur, 0} -> {[finalize_chunk(cur) | acc], [], 0}
        c, {acc, cur, d} -> {acc, [c | cur], d}
      end)

    if depth != 0 do
      {:error, parse_error("color-mix", "unbalanced parens in arguments")}
    else
      {:ok, Enum.reverse([finalize_chunk(current) | pieces])}
    end
  end

  defp finalize_chunk(chars) do
    chars
    |> Enum.reverse()
    |> List.to_string()
    |> String.trim()
  end

  # ---- token resolution ----------------------------------------------------

  # Each `resolve_*` takes a token and an optional bindings map (for
  # relative color syntax). Returns `{:ok, value}` or `{:error,
  # reason}`.

  # Numeric resolution: produces a bare float.
  defp resolve_number(:none, _bindings) do
    {:ok, 0.0}
  end

  defp resolve_number(token, bindings) do
    case eval_component(token, bindings, nil) do
      {:ok, {:number, n}} -> {:ok, n}
      {:ok, {:percent, _}} -> {:error, parse_error("Expected a number, not a percentage")}
      {:error, _} = err -> err
    end
  end

  # Percent resolution: produces the raw percent (e.g. 50.0 for "50%").
  # Accepts:
  #   * `:none`             → 0.0
  #   * `{:percent, p}`     → p
  #   * an identifier bound to a percent-domain number — captured by
  #     `from <color>` for `hsl()` `s`/`l`, `hwb()` `w`/`b` etc., and
  #     stored already in percent units.
  #   * a calc() expression evaluated in the same number domain as
  #     the binding it references.
  defp resolve_percent(:none, _bindings, _label) do
    {:ok, 0.0}
  end

  defp resolve_percent({:ident, _} = token, bindings, _label) when not is_nil(bindings) do
    case eval_component(token, bindings, nil) do
      {:ok, {:number, n}} -> {:ok, n}
      {:error, _} = err -> err
    end
  end

  defp resolve_percent({:func, "calc", _} = token, bindings, _label) when not is_nil(bindings) do
    case eval_component(token, bindings, nil) do
      {:ok, {:number, n}} -> {:ok, n}
      {:error, _} = err -> err
    end
  end

  defp resolve_percent(token, bindings, label) do
    case eval_component(token, bindings, nil) do
      {:ok, {:percent, p}} -> {:ok, p}
      _ -> {:error, parse_error("Expected a percentage for #{label}")}
    end
  end

  # Either: percent (scaled to ref) or bare number.
  defp resolve_percent_or_number(:none, _bindings, _ref) do
    {:ok, 0.0}
  end

  defp resolve_percent_or_number(token, bindings, ref) do
    case eval_component(token, bindings, nil) do
      {:ok, {:percent, p}} -> {:ok, p / 100 * ref}
      {:ok, {:number, n}} -> {:ok, n}
      {:error, _} = err -> err
    end
  end

  # Unit (0..1) resolution from either a percent or a number in [0,1].
  defp resolve_unit(:none, _, _) do
    {:ok, 0.0}
  end

  defp resolve_unit(token, bindings, _label) do
    case eval_component(token, bindings, nil) do
      {:ok, {:percent, p}} -> {:ok, p / 100}
      {:ok, {:number, n}} -> {:ok, n}
      {:error, _} = err -> err
    end
  end

  # Hue resolution: returns degrees in any range; caller does the wrapping.
  defp resolve_hue(:none, _bindings) do
    {:ok, 0.0}
  end

  defp resolve_hue({:number, n}, _bindings) do
    {:ok, n * 1.0}
  end

  defp resolve_hue({:percent, _}, _) do
    {:error, parse_error("Hue cannot be a percentage")}
  end

  defp resolve_hue({:ident, ident}, bindings) do
    case bindings && Map.fetch(bindings, ident) do
      {:ok, value} -> {:ok, value * 1.0}
      _ -> {:error, parse_error("Unknown identifier `#{ident}` in hue position")}
    end
  end

  defp resolve_hue({:func, "calc", body}, bindings) do
    with {:ok, ast} <- Calc.parse(body),
         {:ok, value} <- Calc.evaluate(ast, bindings || %{}) do
      {:ok, value * 1.0}
    end
  end

  defp resolve_hue({:hue, n, unit}, _bindings) do
    {:ok, hue_to_deg(n, unit)}
  end

  defp resolve_hue(other, _) do
    {:error, parse_error("Invalid hue token #{inspect(other)}")}
  end

  defp resolve_alpha(nil, _bindings) do
    {:ok, nil}
  end

  defp resolve_alpha(:none, _) do
    {:ok, 0.0}
  end

  defp resolve_alpha({:number, n}, _) do
    {:ok, n * 1.0}
  end

  defp resolve_alpha({:percent, p}, _) do
    {:ok, p / 100}
  end

  defp resolve_alpha({:ident, "alpha"}, bindings) when not is_nil(bindings) do
    {:ok, Map.fetch!(bindings, "alpha") * 1.0}
  end

  defp resolve_alpha({:ident, ident}, bindings) when not is_nil(bindings) do
    case Map.fetch(bindings, ident) do
      {:ok, v} -> {:ok, v * 1.0}
      :error -> {:error, parse_error("Unknown alpha identifier `#{ident}`")}
    end
  end

  defp resolve_alpha({:func, "calc", body}, bindings) do
    with {:ok, ast} <- Calc.parse(body),
         {:ok, value} <- Calc.evaluate(ast, bindings || %{}) do
      {:ok, value * 1.0}
    end
  end

  defp resolve_alpha(other, _) do
    {:error, parse_error("Invalid alpha token #{inspect(other)}")}
  end

  # Generic component evaluator: turns a token into either
  # `{:number, n}` or `{:percent, n}`, evaluating calc() and
  # resolving identifier references inside `bindings`.
  #
  # `numeric_scale` is the channel's reference range when an identifier
  # was bound in scaled units (currently used as documentation only).
  defp eval_component({:number, n}, _bindings, _scale) do
    {:ok, {:number, n * 1.0}}
  end

  defp eval_component({:percent, p}, _bindings, _scale) do
    {:ok, {:percent, p * 1.0}}
  end

  defp eval_component({:hue, n, unit}, _bindings, _scale) do
    {:ok, {:number, hue_to_deg(n, unit)}}
  end

  defp eval_component({:ident, ident}, bindings, _scale) when not is_nil(bindings) do
    case Map.fetch(bindings, ident) do
      {:ok, value} -> {:ok, {:number, value * 1.0}}
      :error -> {:error, parse_error("Unknown identifier `#{ident}` in component position")}
    end
  end

  defp eval_component({:ident, ident}, _bindings, _scale) do
    {:error, parse_error("Bare identifier `#{ident}` is only valid inside relative color syntax")}
  end

  defp eval_component({:func, "calc", body}, bindings, _scale) do
    with {:ok, ast} <- Calc.parse(body),
         {:ok, value} <- Calc.evaluate(ast, bindings || %{}) do
      {:ok, {:number, value * 1.0}}
    end
  end

  defp eval_component(other, _, _) do
    {:error, parse_error("Unexpected component token #{inspect(other)}")}
  end

  # ---- legacy hue helpers (used by hue_to_deg in the new path too) ---------

  defp hue_to_deg(n, :deg) do
    n * 1.0
  end

  defp hue_to_deg(n, :rad) do
    n * 180 / :math.pi()
  end

  defp hue_to_deg(n, :grad) do
    n * 360 / 400
  end

  defp hue_to_deg(n, :turn) do
    n * 360
  end

  # ---- serialisation helpers -----------------------------------------------

  defp rgb_css(space, %{r: r, g: g, b: b, alpha: alpha}) do
    "color(#{space} #{trim(r)} #{trim(g)} #{trim(b)}#{alpha_part(alpha)})"
  end

  defp xyz_css(space, %Color.XYZ{x: x, y: y, z: z, alpha: alpha}) do
    "color(#{space} #{trim(x)} #{trim(y)} #{trim(z)}#{alpha_part(alpha)})"
  end

  # CSS defines `lab()`, `lch()` and `xyz-d50` relative to D50 and
  # `xyz-d65` relative to D65, while `Color.convert/2` keeps the
  # white of its input. These bring a color to the white CSS uses.
  defp convert_d50(color, module) do
    with {:ok, xyz} <- convert_xyz(color, :D50) do
      module.from_xyz(xyz)
    end
  end

  defp convert_xyz(color, illuminant) do
    with {:ok, xyz} <- Color.convert(color, Color.XYZ) do
      Color.XYZ.adapt(xyz, illuminant)
    end
  end

  defp srgb_rgb(%Color.SRGB{r: r, g: g, b: b, alpha: a}) do
    "rgb(#{round_byte(r)} #{round_byte(g)} #{round_byte(b)}#{alpha_part(a)})"
  end

  # Rounding to nine places first absorbs the floating-point error a
  # conversion through XYZ leaves, so a channel at exactly half a
  # level (a 50% gray is 127.5) rounds up as a browser rounds it.
  defp round_byte(v) do
    v
    |> max(0.0)
    |> min(1.0)
    |> Kernel.*(255.0)
    |> Float.round(9)
    |> round()
  end

  defp alpha_part(nil) do
    ""
  end

  defp alpha_part(1.0) do
    ""
  end

  defp alpha_part(a) do
    " / #{trim(a)}"
  end

  defp trim(n) when is_integer(n) do
    Integer.to_string(n)
  end

  defp trim(n) when is_float(n) do
    rounded = Float.round(n, 4)

    if rounded == trunc(rounded) do
      Integer.to_string(trunc(rounded))
    else
      :erlang.float_to_binary(rounded, [:compact, decimals: 4])
    end
  end
end
