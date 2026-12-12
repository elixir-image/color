defmodule Color.CSS do
  @moduledoc """
  CSS Color Module Level 4 / 5 parsing and serialisation.

  `parse/1` accepts any of:

  * Hex — `#fff`, `#ffffff`, `#ffff` (RGBA), `#ffffffff` (RRGGBBAA).

  * Named — `red`, `rebeccapurple`, `"Misty Rose"`, `:transparent`.

  * `rgb()` / `rgba()` — `rgb(255 0 0)`, `rgb(255, 0, 0)`,
    `rgb(255 0 0 / 50%)`, `rgba(255, 0, 0, 0.5)`. Both the legacy
    comma-separated and the modern whitespace-separated forms are
    accepted, but not a mixture of the two, and the modern form takes
    its alpha after a `/`.

  * `hsl()` / `hsla()` — `hsl(0 100% 50%)`, `hsl(0deg 100% 50% / .5)`,
    `hsl(0 100 50)`, `hsl(0, 100%, 50%)`. The legacy form requires
    percentages.

  * `hwb()` — `hwb(0 0% 0%)`, `hwb(0 0 0)`.

  * `lab()` / `lch()` — `lab(50% 40 30)`, `lch(50% 40 30deg)`.
    The lightness accepts `%` or the raw `L` value; `lab` / `lch`
    use the CIE 1976 `L*a*b*` / `LCHab` definitions with a D50
    reference white as specified by CSS Color 4. A percentage of `a`
    or `b` is of 125, and of the `lch` chroma of 150.

  * `oklab()` / `oklch()` — `oklab(63% 0.2 0.1)`, `oklch(63% 50% 30)`.
    A percentage of `a`, `b` or the chroma is of 0.4.

  * `color()` — `color(srgb 1 0 0)`, `color(display-p3 1 0 0)`,
    `color(rec2020 1 0 0)`, `color(prophoto-rgb 1 0 0)`,
    `color(xyz-d65 0.95 1 1.09)`, `color(xyz-d50 ...)`,
    `color(a98-rgb 1 0 0)`, `color(srgb-linear 100% 0% 0%)`. `srgb` returns
    `Color.SRGB` and `a98-rgb` returns `Color.AdobeRGB`. `srgb-linear`,
    `display-p3`, `rec2020` and `prophoto-rgb` return a linear
    `Color.RGB` in the `:SRGB`, `:P3_D65`, `:Rec2020` or `:ProPhoto`
    working space; the last three are gamma-encoded in CSS, so their
    channels are decoded on parse and encoded again by `to_css/2`.
    `rec2020` uses the 2.4 gamma of the CSS Color 4 editor's draft,
    not the BT.2020 curve of `Color.Rec2020`.

  * `device-cmyk()` *(CSS Color 5)* — `device-cmyk(0% 100% 100% 0%)`,
    `device-cmyk(0 1 1 0 / 50%)`, `device-cmyk(0, 1, 1, 0)`. Returns
    a `Color.CMYK` struct.

  * `color-mix()` *(CSS Color 5)* —
    `color-mix(in oklch, red 40%, blue)`,
    `color-mix(in lab, red, blue 30%)`. The first argument is
    `in <space>`, any CSS Color 5 interpolation space: `srgb`,
    `srgb-linear`, `display-p3`, `a98-rgb`, `prophoto-rgb`, `rec2020`,
    `lab`, `oklab`, `xyz`, `xyz-d50`, `xyz-d65`, `hsl`, `hwb`, `lch` or
    `oklch`. The last four have a hue, and may be followed by
    `shorter hue`, `longer hue`, `increasing hue` or `decreasing hue`.
    The remaining two arguments are colors, each with an optional
    percentage from 0% to 100% before or after it, scaled to sum to
    100%. The result is made more transparent when they sum to less,
    and not when they sum to more.
    The mixed result is returned in the interpolation space (`hwb` as
    `Color.HSV`). Alpha is premultiplied, and the hue of an achromatic
    color takes the other color's hue, as CSS Color 4 specifies.

  * Relative color syntax *(CSS Color 5)* — `rgb(from <color> r g b)`,
    `oklch(from <color> l c calc(h + 30))`, etc. Inside the function
    body the source color's components are bound to identifiers
    (`r`/`g`/`b` for `rgb()`, `h`/`s`/`l` for `hsl()`, `l`/`c`/`h` for
    LCH-style spaces, etc) and `alpha` is always available. Components
    may be referenced bare or wrapped in `calc()`. An alpha that is not
    given is the source color's.

  * `none` keyword *(CSS Color 4)* — `rgb(none 0 0)`,
    `oklch(0.7 none 30)`. A channel of `none` is treated as the
    space's neutral default (zero in the relevant unit).

  * `calc()` — `rgb(calc(255 / 2) 0 0)`,
    `lab(calc(50 + 10) 0 0)`, `hsl(calc(0.25turn + 10deg) 50 50)`.
    Inside relative-color syntax, calc()
    expressions can reference the captured component identifiers,
    e.g. `oklch(from teal calc(l + 0.1) c h)`. The constants `e`,
    `pi`, `infinity`, `-infinity` and `NaN` are accepted. A NaN and an
    infinite hue are zero. Any other infinite result is `1.0e15` or
    `-1.0e15`, the largest channel the library accepts, before the
    clamping any other value has.

  `to_css/2` serialises any color struct back to one of these forms.
  The default serialiser choice follows the struct type.

  """

  alias Color.CSS.{Calc, Numeric, Space, Tokenizer}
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

  # The `:as` forms of `to_css/2` and the struct each serialises.
  @css_form_modules %{
    rgb: Color.SRGB,
    hex: Color.SRGB,
    color: Color.SRGB,
    hsl: Color.HSL,
    lab: Color.Lab,
    lch: Color.LCHab,
    oklab: Color.Oklab,
    oklch: Color.Oklch
  }

  # The magnitude `Color.CSS.Calc` gives an infinite result.
  @infinite Color.Guards.max_channel()

  # The functions with a legacy, comma-separated form.
  @legacy_functions ["rgb", "rgba", "hsl", "hsla", "device-cmyk"]

  @css_forms [:rgb, :hex, :hsl, :lab, :lch, :oklab, :oklch, :color]

  # Structs that serialise as `color()` by default.
  @color_function_structs [Color.RGB, Color.AdobeRGB, Color.Rec2020, Color.XYZ]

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

  # The interpolation spaces with a hue, which alone take a hue method.
  @polar_mix_spaces ["hsl", "hwb", "lch", "oklch"]

  @hue_modes %{
    "shorter" => :shorter,
    "longer" => :longer,
    "increasing" => :increasing,
    "decreasing" => :decreasing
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

      iex> {:ok, c} = Color.CSS.parse("rgb(255 0 0 / 2)")
      iex> c.alpha
      1.0

      iex> {:ok, c} = Color.CSS.parse("rgb(255 0 0 / 150%)")
      iex> c.alpha
      1.0

      iex> {:ok, c} = Color.CSS.parse("rgb(255 0 0 / -1)")
      iex> c.alpha
      0.0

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
    if String.valid?(input) do
      input
      |> String.trim()
      |> parse_trimmed()
    else
      {:error, %Color.InvalidColorError{value: input, reason: "is not valid UTF-8"}}
    end
  end

  def parse(other) do
    {:error, %Color.InvalidColorError{value: other, reason: "expected a CSS color string"}}
  end

  defp parse_trimmed(trimmed) do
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

  * `:as` converts the color and writes it in another form. One of
    `:rgb`, `:hex`, `:hsl`, `:lab`, `:lch`, `:oklab`, `:oklch` or
    `:color`. `:color` keeps a color that is already written as
    `color()` and writes any other as `color(srgb …)`.

  ### Returns

  * A string. Raises the exception `Color.to_css/2` returns in an
    `:error` tuple, for a color that is not valid or an unknown option
    or `:as` value.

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
  def to_css(color, options \\ []) do
    case Color.to_css(color, options) do
      {:ok, css} -> css
      {:error, exception} -> raise exception
    end
  end

  # Serialises a color that `Color.to_css/2` has checked.
  @doc false
  @spec serialise(term(), keyword()) :: {:ok, String.t()} | {:error, Exception.t()}
  def serialise(color, options) do
    with {:ok, form} <- css_form(options),
         {:ok, color} <- to_form(color, form) do
      css(color, form)
    end
  end

  defp css_form(options) do
    with :ok <- Color.Options.check_keys(options, [:as]) do
      form = Keyword.get(options, :as)

      if is_nil(form) or form in @css_forms do
        {:ok, form}
      else
        {:error, %Color.InvalidArgumentError{argument: :as, value: form, valid: @css_forms}}
      end
    end
  end

  # Converts a color to the struct the `:as` form serialises. `:color`
  # keeps a color that already serialises as `color()`, and writes any
  # other as `color(srgb …)`.
  defp to_form(color, nil) do
    {:ok, color}
  end

  defp to_form(%module{} = color, :color) when module in @color_function_structs do
    {:ok, color}
  end

  defp to_form(color, form) do
    Color.convert(color, Map.fetch!(@css_form_modules, form))
  end

  defp css(%Color.SRGB{} = c, :hex) do
    {:ok, Color.SRGB.to_hex(c)}
  end

  defp css(%Color.SRGB{} = c, :color) do
    {:ok, rgb_css("srgb", c)}
  end

  defp css(%Color.SRGB{} = c, _form) do
    {:ok, srgb_rgb(c)}
  end

  defp css(%Color.HSL{} = c, _form) do
    {s, h} = positive_polar(c.s, c.h * 360)
    {:ok, "hsl(#{trim(h)} #{trim(s * 100)}% #{trim(c.l * 100)}%#{alpha_part(c.alpha)})"}
  end

  defp css(%Color.Lab{illuminant: :D50, observer_angle: 2} = c, _form) do
    {:ok, "lab(#{trim(c.l)}% #{trim(c.a)} #{trim(c.b)}#{alpha_part(c.alpha)})"}
  end

  defp css(%Color.Lab{} = c, form) do
    with {:ok, d50} <- Space.convert_d50(c, Color.Lab) do
      css(d50, form)
    end
  end

  defp css(%Color.LCHab{illuminant: :D50, observer_angle: 2} = c, _form) do
    {chroma, h} = positive_polar(c.c, c.h)
    {:ok, "lch(#{trim(c.l)}% #{trim(chroma)} #{trim(h)}#{alpha_part(c.alpha)})"}
  end

  defp css(%Color.LCHab{} = c, form) do
    with {:ok, d50} <- Space.convert_d50(c, Color.LCHab) do
      css(d50, form)
    end
  end

  defp css(%Color.Oklab{} = c, _form) do
    {:ok, "oklab(#{trim(c.l * 100)}% #{trim(c.a)} #{trim(c.b)}#{alpha_part(c.alpha)})"}
  end

  defp css(%Color.Oklch{} = c, _form) do
    {chroma, h} = positive_polar(c.c, c.h)
    {:ok, "oklch(#{trim(c.l * 100)}% #{trim(chroma)} #{trim(h)}#{alpha_part(c.alpha)})"}
  end

  defp css(%Color.XYZ{illuminant: :D50, observer_angle: 2} = c, _form) do
    {:ok, xyz_css("xyz-d50", c)}
  end

  defp css(%Color.XYZ{illuminant: illuminant, observer_angle: angle} = c, _form)
       when illuminant in [nil, :D65] and angle in [nil, 2] do
    {:ok, xyz_css("xyz-d65", c)}
  end

  defp css(%Color.XYZ{} = c, form) do
    with {:ok, d65} <- Color.XYZ.adapt(c, :D65) do
      css(d65, form)
    end
  end

  defp css(%Color.AdobeRGB{} = c, _form) do
    {:ok, rgb_css("a98-rgb", c)}
  end

  defp css(%Color.Rec2020{} = c, _form) do
    {:ok, rgb_css("rec2020", Space.encode_rec2020(c))}
  end

  defp css(%Color.RGB{working_space: :SRGB} = c, _form) do
    {:ok, rgb_css("srgb-linear", c)}
  end

  defp css(%Color.RGB{working_space: space} = c, _form)
       when is_map_key(@encoded_rgb_names, space) do
    {:ok, rgb_css(Map.fetch!(@encoded_rgb_names, space), Space.encode_rgb(c))}
  end

  defp css(%Color.RGB{} = c, form) do
    with {:ok, xyz} <- Color.RGB.to_xyz(c) do
      css(xyz, form)
    end
  end

  defp css(%Color.CMYK{} = c, _form) do
    {:ok,
     "device-cmyk(#{trim(c.c * 100)}% #{trim(c.m * 100)}% #{trim(c.y * 100)}% #{trim(c.k * 100)}%#{alpha_part(c.alpha)})"}
  end

  defp css(color, form) do
    with {:ok, srgb} <- Color.convert(color, Color.SRGB) do
      css(srgb, form)
    end
  end

  # ---- parse_function ------------------------------------------------------

  defp parse_function("color-mix", args) do
    parse_color_mix(args)
  end

  defp parse_function(name, args) do
    with {:ok, tokens} <- Tokenizer.tokenize(args) do
      if {:comma} in tokens do
        parse_legacy(name, tokens)
      else
        parse_modern(name, tokens)
      end
    end
  end

  # Split off `from <color>` (relative color syntax) before splitting
  # alpha.
  defp parse_modern(name, tokens) do
    with {:ok, bindings, tokens} <- maybe_extract_from(name, tokens),
         {:ok, components, alpha} <- split_alpha(tokens) do
      parse_components(name, components, alpha, bindings)
    end
  end

  # The legacy syntax separates every value with a comma, the alpha
  # included, and admits neither `none` nor relative colors.
  defp parse_legacy(name, tokens) when name in @legacy_functions do
    with {:ok, values} <- comma_separated(name, tokens, []),
         {:ok, components, alpha} <- legacy_components(name, values) do
      parse_components(name, components, alpha, nil)
    end
  end

  defp parse_legacy(name, _tokens) do
    {:error, parse_error(name, "separates its values with spaces, not commas")}
  end

  defp comma_separated(name, [separator | _rest], _acc) when separator in [{:comma}, {:slash}] do
    {:error, separator_error(name)}
  end

  defp comma_separated(_name, [value], acc) do
    {:ok, Enum.reverse([value | acc])}
  end

  defp comma_separated(name, [value, {:comma} | rest], acc) do
    comma_separated(name, rest, [value | acc])
  end

  defp comma_separated(name, _tokens, _acc) do
    {:error, separator_error(name)}
  end

  defp separator_error(name) do
    parse_error(name, "must separate its values either all with commas or all with spaces")
  end

  defp legacy_components("device-cmyk", values) do
    check_legacy_types("device-cmyk", values, nil)
  end

  defp legacy_components(name, [first, second, third, alpha]) do
    check_legacy_types(name, [first, second, third], alpha)
  end

  defp legacy_components(name, values) do
    check_legacy_types(name, values, nil)
  end

  defp check_legacy_types(name, values, alpha) do
    types = Enum.map(values, &value_type/1)

    if legacy_types?(name, types) and legacy_alpha?(alpha) do
      {:ok, values, alpha}
    else
      {:error, parse_error(name, legacy_expectation(name))}
    end
  end

  defp legacy_types?(name, types) when name in ["rgb", "rgba"] do
    types in [[:number, :number, :number], [:percent, :percent, :percent]]
  end

  defp legacy_types?(name, types) when name in ["hsl", "hsla"] do
    types in [[:number, :percent, :percent], [:hue, :percent, :percent]]
  end

  defp legacy_types?("device-cmyk", types) do
    types == [:number, :number, :number, :number]
  end

  defp legacy_alpha?(nil) do
    true
  end

  defp legacy_alpha?(alpha) do
    value_type(alpha) in [:number, :percent]
  end

  defp legacy_expectation(name) when name in ["rgb", "rgba"] do
    "expects 3 numbers or 3 percentages, and an optional alpha, when separated by commas"
  end

  defp legacy_expectation(name) when name in ["hsl", "hsla"] do
    "expects a hue and 2 percentages, and an optional alpha, when separated by commas"
  end

  defp legacy_expectation("device-cmyk") do
    "expects 4 numbers when separated by commas"
  end

  # A `calc()` that does not parse counts as a number here, so that its
  # own error is the one returned when the channel is resolved.
  defp value_type({:func, "calc", body}) do
    case Calc.parse(body) do
      {:ok, ast} -> legacy_type(Calc.type(ast))
      {:error, _reason} -> :number
    end
  end

  defp value_type({type, _value}) when type in [:number, :percent] do
    type
  end

  defp value_type({:hue, _value, _unit}) do
    :hue
  end

  defp value_type(_token) do
    :other
  end

  defp legacy_type(:angle) do
    :hue
  end

  defp legacy_type(type) do
    type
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

  defp parse_components("device-cmyk", components, alpha, _bindings) do
    cmyk_from_components(components, alpha)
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

  defp maybe_extract_from("device-cmyk", tokens) do
    {:ok, nil, tokens}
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

  defp stringify_token({:hue, value, unit}) do
    "#{value}#{unit}"
  end

  defp stringify_token(:none) do
    "none"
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
      {:ok, Space.encode_rgb(rgb)}
    end
  end

  defp xyz_bindings(color, illuminant) do
    with {:ok, xyz} <- Space.convert_xyz(color, illuminant) do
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
    with {:ok, %Color.Lab{l: l, a: a, b: b, alpha: alpha}} <- Space.convert_d50(color, Color.Lab) do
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
           Space.convert_d50(color, Color.LCHab) do
      {:ok, %{"l" => l, "c" => c, "h" => h, "alpha" => alpha || 1.0}}
    end
  end

  defp lch_bindings(color, Color.Oklch) do
    with {:ok, %Color.Oklch{l: l, c: c, h: h, alpha: alpha}} <- Color.convert(color, Color.Oklch) do
      {:ok, %{"l" => l, "c" => c, "h" => h, "alpha" => alpha || 1.0}}
    end
  end

  # ---- alpha + component splitting ----------------------------------------

  # Split the tokens of the modern syntax, where a `/` introduces the
  # alpha, into components and alpha.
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
    with {:ok, rf} <- resolve_channel(r, bindings, 255),
         {:ok, gf} <- resolve_channel(g, bindings, 255),
         {:ok, bf} <- resolve_channel(b, bindings, 255),
         {:ok, a} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.SRGB{r: rf / 255, g: gf / 255, b: bf / 255, alpha: a}}
    end
  end

  defp parse_rgb(parts, _, _) do
    {:error,
     parse_error("rgb", "expects 3 components, with any alpha after a `/`, got #{length(parts)}")}
  end

  # ---- hsl / hsla ---------------------------------------------------------

  defp parse_hsl([h, s, l], alpha, bindings) do
    with {:ok, hf} <- resolve_hue(h, bindings),
         {:ok, sf} <- resolve_channel(s, bindings, 100),
         {:ok, lf} <- resolve_channel(l, bindings, 100),
         {:ok, a} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.HSL{h: hf / 360, s: hsl_saturation(sf / 100, bindings), l: lf / 100, alpha: a}}
    end
  end

  defp parse_hsl(parts, _, _) do
    {:error,
     parse_error("hsl", "expects 3 components, with any alpha after a `/`, got #{length(parts)}")}
  end

  # CSS Color 4 clamps a saturation below 0% to 0% at parse time. CSS
  # Color 5 does not clamp the channels of a relative color: there a
  # color lighter than white or darker than black has a negative
  # saturation.
  defp hsl_saturation(saturation, nil) do
    max(saturation, 0.0)
  end

  defp hsl_saturation(saturation, _bindings) do
    saturation
  end

  # ---- hwb -----------------------------------------------------------------

  defp parse_hwb([h, w, b], alpha, bindings) do
    with {:ok, hf} <- resolve_hue(h, bindings),
         {:ok, wf} <- resolve_channel(w, bindings, 100),
         {:ok, bf} <- resolve_channel(b, bindings, 100),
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
    with {:ok, lf} <- resolve_channel(l, bindings, 100),
         {:ok, af} <- resolve_channel(a, bindings, 125),
         {:ok, bf} <- resolve_channel(b, bindings, 125),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok,
       %Color.Lab{l: clamp(lf, 0.0, 100.0), a: af, b: bf, alpha: alpha_val, illuminant: :D50}}
    end
  end

  defp parse_lab(parts, _, _) do
    {:error, parse_error("lab", "expects 3 components, got #{length(parts)}")}
  end

  defp parse_lch([l, c, h], alpha, bindings) do
    with {:ok, lf} <- resolve_channel(l, bindings, 100),
         {:ok, cf} <- resolve_channel(c, bindings, 150),
         {:ok, hf} <- resolve_hue(h, bindings),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok,
       %Color.LCHab{
         l: clamp(lf, 0.0, 100.0),
         c: max(cf, 0.0),
         h: hf,
         alpha: alpha_val,
         illuminant: :D50
       }}
    end
  end

  defp parse_lch(parts, _, _) do
    {:error, parse_error("lch", "expects 3 components, got #{length(parts)}")}
  end

  # ---- oklab / oklch -------------------------------------------------------

  defp parse_oklab([l, a, b], alpha, bindings) do
    with {:ok, lf} <- resolve_channel(l, bindings, 1),
         {:ok, af} <- resolve_channel(a, bindings, 0.4),
         {:ok, bf} <- resolve_channel(b, bindings, 0.4),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.Oklab{l: clamp(lf, 0.0, 1.0), a: af, b: bf, alpha: alpha_val}}
    end
  end

  defp parse_oklab(parts, _, _) do
    {:error, parse_error("oklab", "expects 3 components, got #{length(parts)}")}
  end

  defp parse_oklch([l, c, h], alpha, bindings) do
    with {:ok, lf} <- resolve_channel(l, bindings, 1),
         {:ok, cf} <- resolve_channel(c, bindings, 0.4),
         {:ok, hf} <- resolve_hue(h, bindings),
         {:ok, alpha_val} <- resolve_alpha(alpha, bindings) do
      {:ok, %Color.Oklch{l: clamp(lf, 0.0, 1.0), c: max(cf, 0.0), h: hf, alpha: alpha_val}}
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
    with {:ok, rf} <- resolve_channel(r, bindings, 1),
         {:ok, gf} <- resolve_channel(g, bindings, 1),
         {:ok, bf} <- resolve_channel(b, bindings, 1),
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
    Space.decode_rgb(encoded)
  end

  defp parse_color_xyz(space, [x, y, z], alpha, bindings) do
    with {:ok, xf} <- resolve_channel(x, bindings, 1),
         {:ok, yf} <- resolve_channel(y, bindings, 1),
         {:ok, zf} <- resolve_channel(z, bindings, 1),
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

  defp cmyk_from_components([c, m, y, k], alpha) do
    with {:ok, cf} <- resolve_channel(c, nil, 1),
         {:ok, mf} <- resolve_channel(m, nil, 1),
         {:ok, yf} <- resolve_channel(y, nil, 1),
         {:ok, kf} <- resolve_channel(k, nil, 1),
         {:ok, alpha_val} <- resolve_alpha(alpha, nil) do
      {:ok, %Color.CMYK{c: cf, m: mf, y: yf, k: kf, alpha: alpha_val}}
    end
  end

  defp cmyk_from_components(components, _alpha) do
    {:error, parse_error("device-cmyk", "expects 4 components, got #{length(components)}")}
  end

  # ---- color-mix() --------------------------------------------------------

  # color-mix(in <space> [<hue-mode> hue], <color> && <percent>?, <color> && <percent>?)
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
    case Map.fetch(@mix_spaces, space) do
      {:ok, module} ->
        with {:ok, hue_mode} <- mix_hue_mode(space, rest) do
          {:ok, {module, hue_mode}}
        end

      :error ->
        {:error, parse_error("color-mix", "unknown interpolation space #{inspect(space)}")}
    end
  end

  defp mix_method_from_tokens(_tokens) do
    {:error, parse_error("color-mix", "first argument must be `in <space>`")}
  end

  defp mix_hue_mode(_space, []) do
    {:ok, :shorter}
  end

  defp mix_hue_mode(space, [{:ident, mode}, {:ident, "hue"}])
       when space in @polar_mix_spaces and is_map_key(@hue_modes, mode) do
    {:ok, Map.fetch!(@hue_modes, mode)}
  end

  defp mix_hue_mode(space, _tokens) when space in @polar_mix_spaces do
    {:error,
     parse_error(
       "color-mix",
       "expected `shorter hue`, `longer hue`, `increasing hue` or `decreasing hue` " <>
         "after `in #{space}`"
     )}
  end

  defp mix_hue_mode(space, _tokens) do
    {:error, parse_error("color-mix", "nothing may follow `in #{space}`, which has no hue")}
  end

  defp parse_mix_color(text) do
    with {:ok, tokens} <- Tokenizer.tokenize(text),
         {color_tokens, percentage} = split_mix_percentage(tokens),
         {:ok, fraction} <- mix_fraction(percentage),
         {:ok, color} <- parse(Enum.map_join(color_tokens, " ", &stringify_token/1)) do
      {:ok, color, fraction}
    end
  end

  # The percentage, if there is one, comes before or after the color.
  defp split_mix_percentage([first | rest] = tokens) do
    last = List.last(tokens)

    cond do
      mix_percentage?(first) -> {rest, first}
      mix_percentage?(last) -> {Enum.drop(tokens, -1), last}
      true -> {tokens, nil}
    end
  end

  defp split_mix_percentage([]) do
    {[], nil}
  end

  defp mix_percentage?({:percent, _value}) do
    true
  end

  defp mix_percentage?({:func, "calc", _body}) do
    true
  end

  defp mix_percentage?(_token) do
    false
  end

  # CSS Color 5 restricts the percentage to [0, 100]. A literal outside
  # it is invalid, and a `calc()` is clamped to it, as CSS Values 4 has
  # for every range.
  defp mix_fraction(nil) do
    {:ok, nil}
  end

  defp mix_fraction({:percent, value}) when value >= 0 and value <= 100 do
    {:ok, value / 100}
  end

  defp mix_fraction({:percent, _value} = token) do
    {:error,
     parse_error(
       "color-mix",
       "the percentage #{stringify_token(token)} is outside the range 0% to 100%"
     )}
  end

  defp mix_fraction({:func, "calc", body}) do
    with {:ok, {type, value}} <- eval_calc(body, nil) do
      if type == :percent do
        {:ok, min(max(value, 0.0), 100.0) / 100}
      else
        {:error, parse_error("color-mix", "expected a percentage, got calc(#{body})")}
      end
    end
  end

  defp do_color_mix(space, hue_mode, color1, p1, color2, p2) do
    {t, scale} = mix_t(p1, p2)

    with {:ok, ca} <- to_mix_space(space, color1),
         {:ok, cb} <- to_mix_space(space, color2) do
      mixed =
        space
        |> lerp_kind()
        |> Color.Interpolation.interpolate(ca, cb, t, hue_mode)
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
      {:ok, Space.encode_rgb(rgb)}
    end
  end

  defp to_mix_space({:d50, module}, color) do
    Space.convert_d50(color, module)
  end

  defp to_mix_space({:xyz, illuminant}, color) do
    Space.convert_xyz(color, illuminant)
  end

  defp to_mix_space(:hwb, color) do
    with {:ok, %Color.HSV{alpha: alpha} = hsv} <- Color.convert(color, Color.HSV) do
      {h, w, b} = Space.hsv_to_hwb(hsv)
      {:ok, %{h: h, w: w, b: b, alpha: alpha}}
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
    Space.decode_rgb(rgb)
  end

  defp from_mix_space(%{h: h, w: w, b: b, alpha: alpha}, :hwb) do
    Space.hwb_to_hsv(h, w, b, alpha)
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
  # * If both are given and they don't sum to 100%, t = p2 / (p1 + p2),
  #   and if they sum to less the result alpha is multiplied by (p1 + p2).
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
      true -> {p2 / sum, min(sum, 1.0)}
    end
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

  # A channel that is a number or a percentage of `reference`, the value
  # CSS gives 100% for that channel. An identifier bound by `from
  # <color>` is a number in the same range.
  defp resolve_channel(:none, _bindings, _reference) do
    {:ok, 0.0}
  end

  defp resolve_channel(token, bindings, reference) do
    case eval_component(token, bindings) do
      {:ok, {:percent, percent}} -> {:ok, percent * reference / 100}
      {:ok, {:number, number}} -> {:ok, number}
      {:error, _reason} = error -> error
    end
  end

  defp resolve_hue(:none, _bindings) do
    {:ok, 0.0}
  end

  defp resolve_hue({:hue, value, unit}, _bindings) do
    {:ok, normalize_hue(Numeric.to_degrees(value, unit))}
  end

  defp resolve_hue({:func, "calc", body}, bindings) do
    with {:ok, {type, value}} <- eval_calc(body, bindings) do
      calc_hue(type, value)
    end
  end

  defp resolve_hue(token, bindings) do
    with {:ok, {type, value}} <- eval_component(token, bindings) do
      calc_hue(type, value)
    end
  end

  defp calc_hue(:percent, _value) do
    {:error, parse_error("Hue cannot be a percentage")}
  end

  defp calc_hue(_number_or_angle, degrees) do
    {:ok, normalize_hue(degrees)}
  end

  # CSS Values 4 clamps an angle that is out of range, as an infinite one
  # is, to a multiple of 360 degrees.
  defp normalize_hue(degrees) when abs(degrees) >= @infinite do
    0.0
  end

  defp normalize_hue(degrees) do
    degrees
  end

  defp resolve_alpha(nil, nil) do
    {:ok, nil}
  end

  # CSS Color 5: an alpha omitted from a relative color is the source
  # color's, not 100%. An opaque color carries no alpha.
  defp resolve_alpha(nil, %{"alpha" => alpha}) do
    if alpha >= 1.0 do
      {:ok, nil}
    else
      {:ok, clamp_alpha(alpha)}
    end
  end

  defp resolve_alpha(:none, _) do
    {:ok, 0.0}
  end

  # CSS Color 4 clamps an alpha outside `[0, 1]` at parse time, so
  # `rgb(255 0 0 / 2)` is opaque red and `/ -1` is fully transparent.
  defp resolve_alpha({:number, n}, _) do
    {:ok, clamp_alpha(n)}
  end

  defp resolve_alpha({:percent, p}, _) do
    {:ok, clamp_alpha(p / 100)}
  end

  defp resolve_alpha({:ident, "alpha"}, bindings) when not is_nil(bindings) do
    {:ok, clamp_alpha(Map.fetch!(bindings, "alpha"))}
  end

  defp resolve_alpha({:ident, ident}, bindings) when not is_nil(bindings) do
    case Map.fetch(bindings, ident) do
      {:ok, v} -> {:ok, clamp_alpha(v)}
      :error -> {:error, parse_error("Unknown alpha identifier `#{ident}`")}
    end
  end

  defp resolve_alpha({:func, "calc", _body} = token, bindings) do
    with {:ok, {type, value}} <- eval_component(token, bindings) do
      resolve_alpha({type, value}, bindings)
    end
  end

  defp resolve_alpha(other, _) do
    {:error, parse_error("Invalid alpha token #{inspect(other)}")}
  end

  defp clamp_alpha(value) do
    clamp(value, 0.0, 1.0)
  end

  # CSS Color 4 clamps these at parsed-value time: the alpha, the
  # lightness of `lab()`, `lch()`, `oklab()` and `oklch()` (to `[0, 100]`
  # or `[0, 1]`), and their chroma (to `>= 0`).
  defp clamp(value, low, high) do
    value
    |> max(low)
    |> min(high)
    |> Kernel.*(1.0)
  end

  # Turns a token into `{:number, n}` or `{:percent, n}`, evaluating
  # calc() and resolving identifier references inside `bindings`. An
  # angle is valid only as a hue, which `resolve_hue/2` reads itself.
  defp eval_component({type, value}, _bindings) when type in [:number, :percent] do
    {:ok, {type, value}}
  end

  defp eval_component({:hue, _value, _unit}, _bindings) do
    {:error, angle_error()}
  end

  defp eval_component({:ident, ident}, bindings) when not is_nil(bindings) do
    case Map.fetch(bindings, ident) do
      {:ok, value} -> {:ok, {:number, value * 1.0}}
      :error -> {:error, parse_error("Unknown identifier `#{ident}` in component position")}
    end
  end

  defp eval_component({:ident, ident}, _bindings) do
    {:error, parse_error("Bare identifier `#{ident}` is only valid inside relative color syntax")}
  end

  defp eval_component({:func, "calc", body}, bindings) do
    with {:ok, {type, value}} <- eval_calc(body, bindings) do
      if type == :angle do
        {:error, angle_error()}
      else
        {:ok, {type, value}}
      end
    end
  end

  defp eval_component(other, _bindings) do
    {:error, parse_error("Unexpected component token #{inspect(other)}")}
  end

  defp angle_error do
    parse_error("An angle is only valid as a hue")
  end

  defp eval_calc(body, bindings) do
    with {:ok, ast} <- Calc.parse(body),
         {:ok, value} <- Calc.evaluate(ast, bindings || %{}) do
      calc_result(Calc.type(ast), value)
    end
  end

  defp calc_result(:invalid, _value) do
    {:error,
     parse_error("calc", "combines numbers, percentages or angles that cannot be combined")}
  end

  defp calc_result(type, value) do
    {:ok, {type, value}}
  end

  # ---- serialisation helpers -----------------------------------------------

  # A negative saturation, which a color lighter than white or darker
  # than black has, or a negative chroma is the positive one at the
  # opposite hue. CSS clamps a negative one to 0, so it is written so.
  defp positive_polar(radius, hue) when radius < 0 do
    {-radius, Color.Validation.wrap_hue(hue + 180, 360)}
  end

  defp positive_polar(radius, hue) do
    {radius, hue}
  end

  defp rgb_css(space, %{r: r, g: g, b: b, alpha: alpha}) do
    "color(#{space} #{trim(r)} #{trim(g)} #{trim(b)}#{alpha_part(alpha)})"
  end

  defp xyz_css(space, %Color.XYZ{x: x, y: y, z: z, alpha: alpha}) do
    "color(#{space} #{trim(x)} #{trim(y)} #{trim(z)}#{alpha_part(alpha)})"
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
