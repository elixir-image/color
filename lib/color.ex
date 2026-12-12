defmodule Color do
  @moduledoc """
  Top-level color conversion dispatch.

  Every color struct in this library implements `to_xyz/1` and
  `from_xyz/1`. `convert/2` and `convert/3` use `Color.XYZ` as the hub:
  any source color is converted to `XYZ`, then converted to the
  requested target color.

  The color spaces currently supported are:

  * `Color.XYZ` — CIE 1931 tristimulus.

  * `Color.XyY` — CIE xyY (chromaticity + luminance).

  * `Color.Lab` — CIE 1976 `L*a*b*`.

  * `Color.LCHab` — cylindrical `L*a*b*`.

  * `Color.Luv` — CIE 1976 `L*u*v*`.

  * `Color.LCHuv` — cylindrical `L*u*v*`.

  * `Color.Oklab` — Oklab perceptual color space (Björn Ottosson, 2020),
    defined against D65.

  * `Color.Oklch` — cylindrical Oklab.

  * `Color.HSLuv` / `Color.HPLuv` — perceptually-uniform HSL variants
    built on CIELUV (Boronine 2015).

  * `Color.JzAzBz` — HDR/wide-gamut perceptual space (Safdar et al. 2017).

  * `Color.ICtCp` — Rec. 2100 HDR (PQ or HLG).

  * `Color.IPT` — Ebner & Fairchild 1998, ancestor of Oklab.

  * `Color.CAM16UCS` — CAM16 Color Appearance Model uniform space.

  * `Color.CMYK` — simple subtractive (no ICC).

  * `Color.YCbCr` — digital video with BT.601/709/2020 variants.

  * `Color.SRGB` — companded sRGB working space (D65).

  * `Color.AdobeRGB` — companded Adobe RGB (1998) working space (D65).

  * `Color.AppleRGB` — legacy Apple RGB working space (D65, γ = 1.8).

  * `Color.Rec2020` — wide-gamut ITU-R BT.2020 working space (D65,
    12-bit SDR transfer function).

  * `Color.RGB` — linear RGB in any named working space.

  * `Color.HSL`, `Color.HSV` — non-linear reparameterisations of sRGB.

  All struct modules also expose their own `to_xyz/1` and `from_xyz/1`
  functions directly if you want to skip dispatch.

  ## Building colors with `new/1` and `new/2`

  `new/1` and `new/2` accept any of:

  * A color struct (passed through unchanged, second argument ignored).

  * A hex string (`"#ff0000"`, `"#f80"`, `"#ff000080"`, with or without
    the leading `#`) or a CSS named color (`"rebeccapurple"`).

  * A bare list of 3, 4, or 5 numbers, interpreted as the color space
    given by the optional second argument (default `:srgb`).

  `convert/2` and `convert/3` accept the same inputs, so you can write
  `Color.convert([1.0, 0.0, 0.0], Color.Lab)` without first wrapping
  the list in an `SRGB` struct.

  ### Color space argument

  The second argument to `new/2` (and the `space` implicitly passed
  through `convert/2,3`) is either a short atom or the module for a
  supported color space. The recognised aliases are:

  | Short atom | Module | Notes |
  |---|---|---|
  | `:srgb` | `Color.SRGB` | default |
  | `:adobe_rgb` / `:adobe` | `Color.AdobeRGB` | |
  | `:apple_rgb` / `:apple` | `Color.AppleRGB` | legacy, γ = 1.8 |
  | `:rec2020` / `:bt2020` | `Color.Rec2020` | wide-gamut UHDTV |
  | `:cmyk` | `Color.CMYK` | 4 or 5 channels |
  | `:hsl` | `Color.HSL` | hue in `[0, 1]` |
  | `:hsv` | `Color.HSV` | hue in `[0, 1]` |
  | `:hsluv` | `Color.HSLuv` | hue in degrees, s/l in `[0, 100]` |
  | `:hpluv` | `Color.HPLuv` | hue in degrees, s/l in `[0, 100]` |
  | `:lab` | `Color.Lab` | D65 |
  | `:lch` / `:lchab` | `Color.LCHab` | D65 |
  | `:luv` | `Color.Luv` | D65 |
  | `:lchuv` | `Color.LCHuv` | D65 |
  | `:oklab` | `Color.Oklab` | D65 |
  | `:oklch` | `Color.Oklch` | D65 |
  | `:xyz` | `Color.XYZ` | D65 / 2° |
  | `:xyy` / `:xyY` | `Color.XyY` | D65 / 2° |
  | `:jzazbz` | `Color.JzAzBz` | |
  | `:ictcp` | `Color.ICtCp` | defaults to `transfer: :pq` |
  | `:ipt` | `Color.IPT` | |
  | `:ycbcr` | `Color.YCbCr` | defaults to `variant: :bt709` |
  | `:cam16` / `:cam16_ucs` | `Color.CAM16UCS` | default viewing conditions |

  `Color.RGB` (linear, any working space) is intentionally **not**
  list-constructible via `new/2` — use
  `Color.convert([1.0, 1.0, 1.0], Color.RGB, :Rec2020)` instead.

  ### Validation rules for list inputs

  Validation depends on the space. The table below is the complete
  specification:

  | Category | Spaces | Integer form? | Range check |
  |---|---|---|---|
  | **Strict display** | `:srgb`, `:adobe_rgb`, `:apple_rgb`, `:rec2020`, `:cmyk` | Yes — `0..255`, scaled to `[0.0, 1.0]` | Strict — each channel must be in its exact range |
  | **Strict unit cylindrical** | `:hsl`, `:hsv` | No | Strict — all channels in `[0.0, 1.0]`, hue wraps |
  | **Strict deg/percent cylindrical** | `:hsluv`, `:hpluv` | No | Strict — `h` wraps, `s` and `l` must be in `[0, 100]` |
  | **Permissive 3-channel** | `:lab`, `:luv`, `:oklab`, `:jzazbz`, `:ipt`, `:xyz`, `:xyy`, `:ictcp`, `:ycbcr`, `:cam16_ucs` | No | None — accepts wide-gamut / HDR values; rejects `NaN` and `±∞` |
  | **Permissive cylindrical** | `:lch`, `:lchuv`, `:oklch` | No | None — hue wraps to `[0, 360)`, other channels unrestricted |

  Additional rules that apply across the board:

  * The list is always either 3 or 4 numbers, with 4 meaning "plus
    alpha". `:cmyk` additionally accepts 5 numbers (c, m, y, k,
    alpha).

  * In the **strict display** category, the list must be **uniform**:
    either all integers (assumed `0..255`) or all floats (assumed
    `[0.0, 1.0]`). Mixing integers and floats is an error. Integer
    alpha is also assumed to be `0..255`.

  * **Integer form is only accepted for the three strict display RGB
    spaces.** Every other space rejects integer lists with a clear
    error pointing to the float form.

  * **Permissive validation accepts out-of-nominal-range values**
    because wide-gamut and HDR sources legitimately exceed the
    textbook ranges (e.g. wide-gamut Lab can exceed ±128, HDR Oklab
    can exceed ±0.4, HDR XYZ can exceed `Y = 1.0`). It still rejects
    `NaN` and infinity.

  * **Cylindrical hues are normalised, not errored.** `oklch [0.7,
    0.2, 390.0]` becomes `h = 30.0`, and `oklch [0.7, 0.2, -45.0]`
    becomes `h = 315.0`. The same applies to HSL/HSV hue in `[0, 1]`.

  * **CIE-tagged spaces default to D65 / 2° observer.** If you need a
    different illuminant, construct the struct directly or use
    `Color.XYZ.adapt/3` after the fact.

  ## Alpha

  Every color struct has an `:alpha` field. Alpha is passed straight
  through every conversion — it is never touched by the color math
  itself. The library's API assumes **straight** (unassociated) alpha.
  If you are working with pre-multiplied pixel data, un-premultiply
  before converting (see the "Pre-multiplied alpha" section below and
  `Color.unpremultiply/1` / `Color.premultiply/1`) and re-multiply
  afterwards.

  ## Pre-multiplied alpha

  Pre-multiplied alpha matters only when a color space's transfer
  function is **non-linear** with respect to the RGB channels. In a
  pre-multiplied pixel `(R·a, G·a, B·a, a)`, the stored channels are
  no longer the pixel's true color — they are the color scaled by its
  own coverage. Applying a non-linear operation like sRGB companding
  to `R·a` does not give you `sRGB(R)·a` because
  `(R·a)^γ ≠ R^γ · a^γ`.

  Since this library's forward pipeline is always
  `source → linear RGB → XYZ → target`, and several stages contain
  non-linear steps (sRGB companding, Adobe RGB gamma, the PQ / HLG
  transfer functions, Lab's `f(x)`, Oklab's cube root, CAM16's
  post-adaptation compression, etc.), converting a pre-multiplied
  color directly is **incorrect** and will produce subtly wrong
  output.

  The rule is:

  1. If your color is straight-alpha: just call `convert/2`. The alpha
     value is carried through untouched.

  2. If your color is pre-multiplied: call `Color.unpremultiply/1`,
     then `convert/2`, then `Color.premultiply/1` on the result if you
     still need pre-multiplied output.

  `premultiply/1` and `unpremultiply/1` are only defined for
  `Color.SRGB`, `Color.AdobeRGB` and `Color.RGB` (linear), since
  pre-multiplication is only meaningful in spaces with an RGB tuple.

  """

  import Color.Guards, only: [is_channel: 1]

  @typedoc """
  Any colour struct supported by the library. Used as the parameter
  type of `convert/2,3,4`, `to_xyz/1`, `premultiply/1`,
  `unpremultiply/1`, `luminance/1`, and similar.
  """
  @type t ::
          Color.SRGB.t()
          | Color.AdobeRGB.t()
          | Color.AppleRGB.t()
          | Color.Rec2020.t()
          | Color.RGB.t()
          | Color.Lab.t()
          | Color.LCHab.t()
          | Color.Luv.t()
          | Color.LCHuv.t()
          | Color.Oklab.t()
          | Color.Oklch.t()
          | Color.HSL.t()
          | Color.HSV.t()
          | Color.HSLuv.t()
          | Color.HPLuv.t()
          | Color.CMYK.t()
          | Color.YCbCr.t()
          | Color.JzAzBz.t()
          | Color.ICtCp.t()
          | Color.IPT.t()
          | Color.CAM16UCS.t()
          | Color.XYZ.t()
          | Color.XyY.t()

  @typedoc """
  Anything `Color.new/1,2` accepts: a colour struct, a list of 3, 4
  or 5 numbers, a hex string, a CSS named-colour string, or an
  atom naming a CSS colour. See `Color.new/2` for the full set of
  rules.
  """
  @type input ::
          t()
          | [number()]
          | String.t()
          | atom()

  @typedoc """
  A target colour space module — anything that can appear as the
  second argument to `convert/2,3,4`.
  """
  @type target ::
          Color.SRGB
          | Color.AdobeRGB
          | Color.AppleRGB
          | Color.Rec2020
          | Color.RGB
          | Color.Lab
          | Color.LCHab
          | Color.Luv
          | Color.LCHuv
          | Color.Oklab
          | Color.Oklch
          | Color.HSL
          | Color.HSV
          | Color.HSLuv
          | Color.HPLuv
          | Color.CMYK
          | Color.YCbCr
          | Color.JzAzBz
          | Color.ICtCp
          | Color.IPT
          | Color.CAM16UCS
          | Color.XYZ
          | Color.XyY

  @typedoc """
  A `{:ok, color}` or `{:error, exception_struct}` result. The error
  side is always one of the structured `Color.*Error` exceptions in
  `lib/color/exceptions/`.
  """
  @type result :: {:ok, t()} | {:error, Exception.t()}

  @xyz_hub [
    Color.XYZ,
    Color.XyY,
    Color.Lab,
    Color.LCHab,
    Color.Luv,
    Color.LCHuv,
    Color.Oklab,
    Color.Oklch,
    Color.SRGB,
    Color.AdobeRGB,
    Color.AppleRGB,
    Color.Rec2020,
    Color.HSL,
    Color.HSV,
    Color.HSLuv,
    Color.HPLuv,
    Color.CMYK,
    Color.YCbCr,
    Color.JzAzBz,
    Color.ICtCp,
    Color.IPT,
    Color.CAM16UCS
  ]

  # Spaces defined directly on sRGB channel values. A conversion between
  # two of them goes through `Color.SRGB` alone, never through XYZ, so a
  # value exactly between two 8-bit levels (a 50% gray is 127.5) stays
  # exact and rounds as a browser rounds it.
  @srgb_family [Color.SRGB, Color.HSL, Color.HSV, Color.CMYK]

  # Targets that require a specific reference white. Any source XYZ with
  # a different illuminant is chromatically adapted (Bradford) before
  # being passed to the target's from_xyz/1.
  @fixed_illuminant %{
    Color.SRGB => {:D65, 2},
    Color.AdobeRGB => {:D65, 2},
    Color.AppleRGB => {:D65, 2},
    Color.Rec2020 => {:D65, 2},
    Color.Oklab => {:D65, 2},
    Color.Oklch => {:D65, 2},
    Color.HSL => {:D65, 2},
    Color.HSV => {:D65, 2},
    Color.HSLuv => {:D65, 2},
    Color.HPLuv => {:D65, 2},
    Color.CMYK => {:D65, 2},
    Color.YCbCr => {:D65, 2},
    Color.JzAzBz => {:D65, 2},
    Color.ICtCp => {:D65, 2},
    Color.IPT => {:D65, 2},
    Color.CAM16UCS => {:D65, 2}
  }

  # The named sort keys `sort/2` accepts through `:by`.
  @sort_keys [:luminance, :lightness, :oklab_l, :chroma, :oklch_c, :hue, :oklch_h, :hlv]
  @sort_options [:by, :order]

  # The rendering intents and option keys `convert/3,4` and
  # `convert_many/3,4` accept.
  @intents [:relative_colorimetric, :absolute_colorimetric, :perceptual, :saturation]
  @conversion_options [:working_space, :intent, :bpc, :adaptation]

  @doc """
  Builds a color struct from a variety of inputs.

  ### Arguments

  * `input` is one of:

    * A color struct — checked and returned inside `{:ok, struct}`.
      Every channel must be a number, `:alpha` must be `nil` or a
      number in `[0, 1]`, and the illuminant, observer angle, working
      space, YCbCr variant or ICtCp transfer must be valid. A hue
      outside its range is wrapped into it, as for list input;
      every other value is returned unchanged.

    * A bare list of numbers, interpreted as the color space selected
      by `space` (default `:srgb`). See the "List inputs" section
      below for the detailed rules.

    * A hex string (`"#ff0000"`, `"#ff000080"`, `"#f80"`, or the same
      without the leading `#`).

    * A CSS named color string or atom (`"rebeccapurple"`,
      `:misty_rose`, `"Red"`).

  * `space` is the color space the list is in. One of the short atoms
    (`:srgb`, `:adobe_rgb`, `:cmyk`, `:hsl`, `:hsv`, `:hsluv`,
    `:hpluv`, `:lab`, `:lch` / `:lchab`, `:luv`, `:lchuv`, `:oklab`,
    `:oklch`, `:xyz`, `:xyy`, `:jzazbz`, `:ictcp`, `:ipt`, `:ycbcr`,
    `:cam16_ucs`) or the equivalent module (`Color.SRGB`,
    `Color.Lab`, …). Defaults to `:srgb`. Ignored for non-list
    inputs.

  ### List inputs

  Lists are always either **3** or **4** numbers (4 is a sRGB alpha
  channel, or an HSL/Lab/… alpha channel). `:cmyk` additionally
  accepts **4** or **5** numbers (c, m, y, k, and optionally alpha).

  **Display spaces** (`:srgb`, `:adobe_rgb`, `:apple_rgb`, `:rec2020`,
  `:cmyk`, `:hsl`, `:hsv`, `:hsluv`, `:hpluv`) are **strict**:

  * All elements must be the same numeric type — either **all
    integers** or **all floats**. Mixing is an error.

  * Integer form is **only accepted** for `:srgb`, `:adobe_rgb`,
    `:apple_rgb`, `:rec2020` and `:cmyk`, where each channel is
    assumed to be in `0..255` and is normalised to `[0.0, 1.0]`
    internally.

  * Each channel is range-checked and a value outside the expected
    range is an error.

  **CIE / perceptual / HDR spaces** (`:lab`, `:lch`, `:luv`,
  `:lchuv`, `:oklab`, `:oklch`, `:xyz`, `:xyy`, `:jzazbz`, `:ictcp`,
  `:ipt`, `:ycbcr`, `:cam16_ucs`) are **permissive**:

  * Floats only — integers are rejected with a clear error.

  * NaN and infinity are rejected.

  * Values outside the nominal range are **not** rejected, because
    wide-gamut and HDR inputs legitimately exceed the "textbook"
    ranges for these spaces.

  For any **cylindrical** space (`:lch`, `:lchuv`, `:oklch`,
  `:hsluv`, `:hpluv`, `:hsl`, `:hsv`), hue values are **normalised**
  into the conventional range (not errored) — `370°` becomes `10°`,
  `-45°` becomes `315°`, and so on.

  ### Returns

  * `{:ok, struct}`, or

  * `{:error, exception}` if the input can't be interpreted, or is a
    color struct with a field that fails the checks above.

  ### Examples

      iex> {:ok, c} = Color.new([1.0, 0.5, 0.0])
      iex> {c.r, c.g, c.b}
      {1.0, 0.5, 0.0}

      iex> {:ok, c} = Color.new([255, 128, 0])
      iex> {c.r, Float.round(c.g, 4), c.b}
      {1.0, 0.502, 0.0}

      iex> {:ok, c} = Color.new([53.24, 80.09, 67.2], :lab)
      iex> c.illuminant
      :D65

      iex> {:ok, c} = Color.new([0.63, 0.22, 0.13], :oklab)
      iex> c.__struct__
      Color.Oklab

      iex> {:ok, c} = Color.new([0.7, 0.2, 30.0], :oklch)
      iex> c.h
      30.0

      iex> {:ok, c} = Color.new([0.7, 0.2, -45.0], :oklch)
      iex> c.h
      315.0

      iex> {:ok, c} = Color.new([0.0, 0.5, 1.0, 0.0], :cmyk)
      iex> c.c
      0.0

      iex> {:error, %Color.InvalidComponentError{reason: :mixed_types}} = Color.new([1.0, 0, 0])

      iex> {:error, %Color.InvalidComponentError{reason: :out_of_range, range: {0, 255}}} =
      ...>   Color.new([300, 0, 0])

      iex> {:error, %Color.InvalidComponentError{reason: :integers_not_allowed, space: "Lab"}} =
      ...>   Color.new([1, 2, 3], :lab)

      iex> {:ok, oklch} = Color.new(%Color.Oklch{l: 0.5, c: 0.1, h: 400.0})
      iex> oklch.h
      40.0

      iex> {:error, %Color.InvalidColorError{}} = Color.new(%Color.SRGB{r: "1", g: 0.0, b: 0.0})

  """
  # Maps friendly atoms and module atoms to a canonical short atom.
  @space_aliases %{
    :srgb => :srgb,
    :sRGB => :srgb,
    Color.SRGB => :srgb,
    :adobe_rgb => :adobe_rgb,
    :adobe => :adobe_rgb,
    Color.AdobeRGB => :adobe_rgb,
    :apple_rgb => :apple_rgb,
    :apple => :apple_rgb,
    Color.AppleRGB => :apple_rgb,
    :rec2020 => :rec2020,
    :bt2020 => :rec2020,
    Color.Rec2020 => :rec2020,
    :cmyk => :cmyk,
    Color.CMYK => :cmyk,
    :hsl => :hsl,
    Color.HSL => :hsl,
    :hsv => :hsv,
    Color.HSV => :hsv,
    :hsluv => :hsluv,
    Color.HSLuv => :hsluv,
    :hpluv => :hpluv,
    Color.HPLuv => :hpluv,
    :lab => :lab,
    Color.Lab => :lab,
    :lch => :lch,
    :lchab => :lch,
    Color.LCHab => :lch,
    :luv => :luv,
    Color.Luv => :luv,
    :lchuv => :lchuv,
    Color.LCHuv => :lchuv,
    :oklab => :oklab,
    Color.Oklab => :oklab,
    :oklch => :oklch,
    Color.Oklch => :oklch,
    :xyz => :xyz,
    Color.XYZ => :xyz,
    :xyy => :xyy,
    :xyY => :xyy,
    Color.XyY => :xyy,
    :jzazbz => :jzazbz,
    Color.JzAzBz => :jzazbz,
    :ictcp => :ictcp,
    Color.ICtCp => :ictcp,
    :ipt => :ipt,
    Color.IPT => :ipt,
    :ycbcr => :ycbcr,
    Color.YCbCr => :ycbcr,
    :cam16 => :cam16_ucs,
    :cam16_ucs => :cam16_ucs,
    Color.CAM16UCS => :cam16_ucs
  }

  @spec new(input(), Color.Types.space() | target()) :: result()
  @spec new(input(), atom() | module()) :: result()
  def new(input, space \\ :srgb)

  def new([_, _, _] = list, space) do
    list_to_color(list, space)
  end

  def new([_, _, _, _] = list, space) do
    list_to_color(list, space)
  end

  def new([_, _, _, _, _] = list, space) do
    list_to_color(list, space)
  end

  def new(string, _space) when is_binary(string) do
    trimmed = String.trim(string)

    cond do
      # Hex shorthand or full hex — fast path through SRGB.parse.
      String.starts_with?(trimmed, "#") ->
        Color.SRGB.parse(trimmed)

      # Anything that *looks* like a CSS color function call
      # (`rgb(...)`, `hsl(...)`, `lab(...)`, `oklch(...)`,
      # `color(...)`, `device-cmyk(...)`, `color-mix(...)`, etc.)
      # goes through the full CSS Color 5 parser.
      Regex.match?(
        ~r/^(rgba?|hsla?|hwb|lab|lch|oklab|oklch|color|device-cmyk|color-mix)\s*\(/i,
        trimmed
      ) ->
        Color.CSS.parse(trimmed)

      # Named colours and bare hex.
      true ->
        Color.SRGB.parse(trimmed)
    end
  end

  def new(name, _space) when is_atom(name) and name not in [nil, true, false] do
    Color.SRGB.from_name(name)
  end

  def new(%struct{} = color, _space) do
    if struct in @xyz_hub or struct == Color.RGB do
      Color.Validation.validate_struct(color)
    else
      {:error, %Color.UnsupportedTargetError{target: struct}}
    end
  end

  def new(other, _space) do
    {:error,
     %Color.InvalidColorError{value: other, reason: "input is not a list, string, atom or struct"}}
  end

  defp list_to_color(list, space) do
    case Map.fetch(@space_aliases, space) do
      {:ok, canonical} -> build(canonical, list)
      :error -> {:error, %Color.UnknownColorSpaceError{space: space}}
    end
  end

  # Strict RGB-like
  defp build(:srgb, list) do
    strict_rgb(list, Color.SRGB, "sRGB")
  end

  defp build(:adobe_rgb, list) do
    strict_rgb(list, Color.AdobeRGB, "Adobe RGB")
  end

  defp build(:apple_rgb, list) do
    strict_rgb(list, Color.AppleRGB, "Apple RGB")
  end

  defp build(:rec2020, list) do
    strict_rgb(list, Color.Rec2020, "Rec. 2020")
  end

  # Strict CMYK — 4 or 5 channels
  defp build(:cmyk, list) when length(list) in [4, 5] do
    strict_cmyk(list)
  end

  defp build(:cmyk, list) do
    {:error, %Color.InvalidComponentError{space: "CMYK", value: list, reason: :wrong_count}}
  end

  # Strict unit-range cylindrical (HSL, HSV — hue in [0, 1])
  defp build(:hsl, list) do
    strict_unit_cyl(list, Color.HSL, "HSL", [:h, :s, :l])
  end

  defp build(:hsv, list) do
    strict_unit_cyl(list, Color.HSV, "HSV", [:h, :s, :v])
  end

  # Strict HSLuv / HPLuv (h in [0, 360), s/l in [0, 100])
  defp build(:hsluv, list) do
    strict_deg_percent(list, Color.HSLuv, "HSLuv")
  end

  defp build(:hpluv, list) do
    strict_deg_percent(list, Color.HPLuv, "HPLuv")
  end

  # Permissive 3-channel
  defp build(:lab, list) do
    permissive_3(list, Color.Lab, "Lab", [:l, :a, :b], illuminant: :D65, observer_angle: 2)
  end

  defp build(:luv, list) do
    permissive_3(list, Color.Luv, "Luv", [:l, :u, :v], illuminant: :D65, observer_angle: 2)
  end

  defp build(:oklab, list) do
    permissive_3(list, Color.Oklab, "Oklab", [:l, :a, :b], [])
  end

  defp build(:jzazbz, list) do
    permissive_3(list, Color.JzAzBz, "JzAzBz", [:jz, :az, :bz], [])
  end

  defp build(:ipt, list) do
    permissive_3(list, Color.IPT, "IPT", [:i, :p, :t], [])
  end

  defp build(:cam16_ucs, list) do
    permissive_3(list, Color.CAM16UCS, "CAM16-UCS", [:j, :a, :b], [])
  end

  defp build(:xyz, list) do
    permissive_3(list, Color.XYZ, "XYZ", [:x, :y, :z], illuminant: :D65, observer_angle: 2)
  end

  defp build(:ictcp, list) do
    permissive_3(list, Color.ICtCp, "ICtCp", [:i, :ct, :cp], transfer: :pq)
  end

  defp build(:ycbcr, list) do
    permissive_3(list, Color.YCbCr, "YCbCr", [:y, :cb, :cr], variant: :bt709)
  end

  # Permissive cylindrical (hue wraps to [0, 360))
  defp build(:lch, list) do
    permissive_hue(list, Color.LCHab, "LCHab", [:l, :c, :h],
      illuminant: :D65,
      observer_angle: 2
    )
  end

  defp build(:lchuv, list) do
    permissive_hue(list, Color.LCHuv, "LCHuv", [:l, :c, :h],
      illuminant: :D65,
      observer_angle: 2
    )
  end

  defp build(:oklch, list) do
    permissive_hue(list, Color.Oklch, "Oklch", [:l, :c, :h], [])
  end

  # xyY has a non-standard yY field name, so it gets its own builder.
  defp build(:xyy, list) when length(list) in [3, 4] do
    with {:ok, [a1, a2, a3 | rest]} <- permissive_list(list, "xyY") do
      alpha = List.first(rest)
      fields = [x: a1, y: a2, yY: a3, alpha: alpha, illuminant: :D65, observer_angle: 2]
      {:ok, struct!(Color.XyY, fields)}
    end
  end

  defp build(:xyy, list) do
    {:error, %Color.InvalidComponentError{space: "xyY", value: list, reason: :wrong_count}}
  end

  defp strict_rgb(list, module, label) when length(list) in [3, 4] do
    cond do
      Enum.all?(list, &is_integer/1) ->
        with :ok <- check_int_range(list, 0, 255, label) do
          {:ok, struct!(module, rgb_fields(normalise_ints(list, 255)))}
        end

      Enum.all?(list, &is_float/1) ->
        with :ok <- check_float_range(list, 0.0, 1.0, label) do
          {:ok, struct!(module, rgb_fields(list))}
        end

      Enum.all?(list, &is_number/1) ->
        {:error, %Color.InvalidComponentError{space: label, value: list, reason: :mixed_types}}

      true ->
        {:error, %Color.InvalidComponentError{space: label, value: list, reason: :not_numeric}}
    end
  end

  defp strict_rgb(list, _module, label) do
    {:error, %Color.InvalidComponentError{space: label, value: list, reason: :wrong_count}}
  end

  defp strict_cmyk(list) do
    label = "CMYK"

    cond do
      Enum.all?(list, &is_integer/1) ->
        with :ok <- check_int_range(list, 0, 255, label) do
          {:ok, struct!(Color.CMYK, cmyk_fields(normalise_ints(list, 255)))}
        end

      Enum.all?(list, &is_float/1) ->
        with :ok <- check_float_range(list, 0.0, 1.0, label) do
          {:ok, struct!(Color.CMYK, cmyk_fields(list))}
        end

      Enum.all?(list, &is_number/1) ->
        {:error, %Color.InvalidComponentError{space: label, value: list, reason: :mixed_types}}

      true ->
        {:error, %Color.InvalidComponentError{space: label, value: list, reason: :not_numeric}}
    end
  end

  defp strict_unit_cyl(list, module, label, keys) when length(list) in [3, 4] do
    cond do
      Enum.any?(list, &is_integer/1) ->
        {:error,
         %Color.InvalidComponentError{space: label, value: list, reason: :integers_not_allowed}}

      not Enum.all?(list, &is_float/1) ->
        {:error,
         %Color.InvalidComponentError{space: label, value: list, reason: :floats_required}}

      true ->
        [h | rest] = list
        h = wrap_unit(h)
        list2 = [h | rest]

        with :ok <- check_float_range(list2, 0.0, 1.0, label) do
          {:ok, struct!(module, fields(keys, list2))}
        end
    end
  end

  defp strict_unit_cyl(list, _module, label, _) do
    {:error, %Color.InvalidComponentError{space: label, value: list, reason: :wrong_count}}
  end

  defp strict_deg_percent(list, module, label) when length(list) in [3, 4] do
    cond do
      Enum.any?(list, &is_integer/1) ->
        {:error,
         %Color.InvalidComponentError{space: label, value: list, reason: :integers_not_allowed}}

      not Enum.all?(list, &is_float/1) ->
        {:error,
         %Color.InvalidComponentError{space: label, value: list, reason: :floats_required}}

      true ->
        [h | rest] = list
        h = wrap_360(h)
        {sl_pair, alpha_part} = Enum.split(rest, 2)

        with :ok <- check_float_range(sl_pair, 0.0, 100.0, "#{label} S/L"),
             :ok <- check_alpha(alpha_part, label) do
          struct_fields = [h: h] ++ sl_fields(sl_pair) ++ alpha_field(alpha_part)
          {:ok, struct!(module, struct_fields)}
        end
    end
  end

  defp strict_deg_percent(list, _module, label) do
    {:error, %Color.InvalidComponentError{space: label, value: list, reason: :wrong_count}}
  end

  defp permissive_3(list, module, label, [k1, k2, k3], extras) when length(list) in [3, 4] do
    with {:ok, [v1, v2, v3 | rest]} <- permissive_list(list, label) do
      alpha = List.first(rest)
      struct_fields = [{k1, v1}, {k2, v2}, {k3, v3}, {:alpha, alpha}] ++ extras
      {:ok, struct!(module, struct_fields)}
    end
  end

  defp permissive_3(list, _module, label, _, _) do
    {:error, %Color.InvalidComponentError{space: label, value: list, reason: :wrong_count}}
  end

  defp permissive_hue(list, module, label, [k1, k2, k3], extras) when length(list) in [3, 4] do
    with {:ok, [v1, v2, h | rest]} <- permissive_list(list, label) do
      alpha = List.first(rest)
      struct_fields = [{k1, v1}, {k2, v2}, {k3, wrap_360(h)}, {:alpha, alpha}] ++ extras
      {:ok, struct!(module, struct_fields)}
    end
  end

  defp permissive_hue(list, _module, label, _, _) do
    {:error, %Color.InvalidComponentError{space: label, value: list, reason: :wrong_count}}
  end

  defp permissive_list(list, label) do
    cond do
      Enum.any?(list, &is_integer/1) ->
        {:error,
         %Color.InvalidComponentError{space: label, value: list, reason: :integers_not_allowed}}

      not Enum.all?(list, &is_float/1) ->
        {:error,
         %Color.InvalidComponentError{space: label, value: list, reason: :floats_required}}

      Enum.any?(list, &(&1 != &1)) ->
        {:error, %Color.InvalidComponentError{space: label, value: list, reason: :nan}}

      Enum.any?(list, fn f -> f == :infinity or f == :neg_infinity end) ->
        {:error, %Color.InvalidComponentError{space: label, value: list, reason: :infinity}}

      true ->
        {:ok, list}
    end
  end

  defp rgb_fields([r, g, b]) do
    [r: r, g: g, b: b]
  end

  defp rgb_fields([r, g, b, a]) do
    [r: r, g: g, b: b, alpha: a]
  end

  defp cmyk_fields([c, m, y, k]) do
    [c: c, m: m, y: y, k: k]
  end

  defp cmyk_fields([c, m, y, k, a]) do
    [c: c, m: m, y: y, k: k, alpha: a]
  end

  defp fields([k1, k2, k3], [v1, v2, v3]) do
    [{k1, v1}, {k2, v2}, {k3, v3}]
  end

  defp fields([k1, k2, k3], [v1, v2, v3, a]) do
    [{k1, v1}, {k2, v2}, {k3, v3}, {:alpha, a}]
  end

  defp sl_fields([s, l]) do
    [s: s, l: l]
  end

  defp normalise_ints(list, max) do
    Enum.map(list, fn n -> n / max end)
  end

  defp check_int_range(list, lo, hi, label) do
    if Enum.all?(list, fn n -> n >= lo and n <= hi end) do
      :ok
    else
      {:error,
       %Color.InvalidComponentError{
         space: label,
         value: list,
         range: {lo, hi},
         reason: :out_of_range
       }}
    end
  end

  defp check_float_range(list, lo, hi, label) do
    if Enum.all?(list, fn n -> n >= lo and n <= hi end) do
      :ok
    else
      {:error,
       %Color.InvalidComponentError{
         space: label,
         value: list,
         range: {lo, hi},
         reason: :out_of_range
       }}
    end
  end

  defp check_alpha([], _label) do
    :ok
  end

  defp check_alpha([a], label) do
    check_float_range([a], 0.0, 1.0, "#{label} alpha")
  end

  defp alpha_field([]) do
    []
  end

  defp alpha_field([a]) do
    [alpha: a]
  end

  defp wrap_unit(h) do
    r = :math.fmod(h, 1.0)

    if r < 0 do
      r + 1.0
    else
      r
    end
  end

  defp wrap_360(h) do
    r = :math.fmod(h, 360)

    if r < 0 do
      r + 360
    else
      r
    end
  end

  @doc """
  Converts a color to a different color space.

  `color` may be anything accepted by `new/1`, including a bare list
  `[r, g, b]` or `[r, g, b, a]` (interpreted as sRGB), a hex string, a
  CSS named color, or a color struct.

  For `Color.RGB` (linear, any working space) pass the working-space
  atom as the third argument, or as the `:working_space` option.

  A color that is already in the target space (for `Color.RGB`, in the
  target working space) is checked as `new/1` checks any struct, and
  then returned with its values and parameters, such as a YCbCr
  `:variant` or an ICtCp `:transfer`, rather than converted through
  XYZ and back. Only a hue outside its range is wrapped, and the gamut
  mapping of the `:perceptual` and `:saturation` intents still
  applies.

  A conversion between `Color.SRGB`, `Color.HSL`, `Color.HSV` and
  `Color.CMYK` goes through sRGB alone, not XYZ, so a value exactly
  between two 8-bit levels stays exact: `"hsl(0 0% 50%)"` is
  `#808080`, as in a browser.

  ### Arguments

  * `color` is any input accepted by `new/1`.

  * `target` is the target module (for example `Color.Lab`, `Color.SRGB`).

  * `options` is a keyword list — see below. For a `Color.RGB` target
    it may instead be the working-space atom, as in
    `convert(color, Color.RGB, :SRGB)`.

  ### Options

  * `:working_space` — the working space of a `Color.RGB` target, such
    as `:SRGB`, `:Adobe` or `:P3_D65`. Required for `Color.RGB` and an
    error for any other target.

  * `:intent` — the ICC rendering intent. One of:

    * `:relative_colorimetric` (default) — chromatically adapt the
      source white to the target white using Bradford. Out-of-gamut
      colors are **not** altered; any clipping is left to the caller
      or deferred to a later step. This matches the current
      default behaviour.

    * `:absolute_colorimetric` — **no** chromatic adaptation. The
      source XYZ is handed to the target's `from_xyz/1` verbatim.
      Use this when you want to preserve the exact XYZ values
      regardless of reference-white mismatch.

    * `:perceptual` — chromatically adapt **and** gamut-map so the
      result is inside the target's gamut (when the target has a
      gamut, i.e. an RGB working space). The gamut-mapping algorithm
      is CSS Color 4's Oklch binary search (same as
      `Color.Gamut.to_gamut/3` with `method: :oklch`).

    * `:saturation` — currently an alias for `:perceptual`. Treated
      as a gamut-compressing intent. (A true "saturation" intent
      that preserves chroma at the cost of hue shift is deferred to
      a future version.)

  * `:bpc` — `true` to apply black point compensation after chromatic
    adaptation, `false` (default) to skip it. See
    `Color.XYZ.apply_bpc/3`.

  * `:adaptation` — the chromatic adaptation method used by
    `:relative_colorimetric` and `:perceptual`. One of `:bradford`
    (default), `:xyz_scaling`, `:von_kries`, `:sharp`, `:cmccat2000`,
    `:cat02`.

  ### Returns

  * `{:ok, %target{}}` on success, or

  * `{:error, %Color.InvalidArgumentError{}}` when an option key is
    unknown, an option value is invalid, `options` is not a keyword
    list, or `:working_space` is given for a target other than
    `Color.RGB`. Options are checked before any conversion, so this
    holds even when `color` is already in the target space, or

  * `{:error, %Color.UnsupportedTargetError{}}` when `target` is not a
    supported color space, or

  * `{:error, %Color.InvalidColorError{}}` when a channel is larger in
    magnitude than `1.0e15`, or the color converts to XYZ that is, or

  * `{:error, exception}` when `color` cannot be parsed or converted.

  ### Examples

      iex> {:ok, lab} = Color.convert(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0}, Color.Lab)
      iex> {Float.round(lab.l, 2), Float.round(lab.a, 2), Float.round(lab.b, 2)}
      {53.24, 80.09, 67.2}

      iex> {:ok, lab} = Color.convert([1.0, 0.0, 0.0], Color.Lab)
      iex> Float.round(lab.l, 2)
      53.24

      iex> {:ok, srgb} = Color.convert("#ff0000", Color.SRGB)
      iex> {Float.round(srgb.r, 6), Float.round(srgb.g, 6), Float.round(srgb.b, 6)}
      {1.0, 0.0, 0.0}

      iex> {:ok, srgb} = Color.convert(%Color.Lab{l: 53.2408, a: 80.0925, b: 67.2032}, Color.SRGB)
      iex> {Float.round(srgb.r, 3), Float.round(srgb.g, 3), Float.round(srgb.b, 3)}
      {1.0, 0.0, 0.0}

      iex> {:error, %Color.InvalidArgumentError{argument: :intent}} =
      ...>   Color.convert("red", Color.Lab, intent: :bogus)

      iex> {:ok, c} = Color.convert([1.0, 0.0, 0.0, 0.5], Color.Lab)
      iex> c.alpha
      0.5

      iex> Color.convert(%Color.SRGB{r: 0.5, g: 0.5, b: 0.5}, Color.SRGB)
      {:ok, %Color.SRGB{r: 0.5, g: 0.5, b: 0.5, alpha: nil}}

      iex> {:ok, rgb} = Color.convert("white", Color.RGB, :SRGB)
      iex> {Float.round(rgb.r, 6), Float.round(rgb.g, 6), Float.round(rgb.b, 6)}
      {1.0, 1.0, 1.0}

  Wide-gamut Display P3 red gamut-mapped into sRGB via the
  `:perceptual` intent:

      iex> p3_red = %Color.RGB{r: 1.0, g: 0.0, b: 0.0, working_space: :P3_D65}
      iex> {:ok, mapped} = Color.convert(p3_red, Color.SRGB, intent: :perceptual)
      iex> Color.Gamut.in_gamut?(mapped, :SRGB)
      true

  """
  @spec convert(input(), target(), Color.Types.working_space() | keyword()) :: result()
  def convert(color, target, options \\ [])

  def convert(color, Color.RGB, working_space) when is_atom(working_space) do
    do_convert(color, Color.RGB, working_space: working_space)
  end

  # `:working_space` is the canonical option-list form for picking the
  # destination linear-RGB working space. The positional form
  # `convert/4` is kept as sugar.
  def convert(color, target, options) when is_list(options) do
    do_convert(color, target, options)
  end

  def convert(_color, _target, options) do
    Color.Options.not_a_keyword_list_error(options)
  end

  @doc """
  Converts a color to `Color.RGB` (linear) in the given working space
  with rendering-intent options.

  ### Arguments

  * `color` is any supported color struct or input accepted by `new/1`.

  * `target` must be `Color.RGB`.

  * `working_space` is an atom naming an RGB working space (for
    example `:SRGB`, `:Adobe`, `:ProPhoto`).

  * `options` is a keyword list.

  ### Options

  * Takes the `:intent`, `:bpc` and `:adaptation` options of
    `convert/3`.

  ### Returns

  * `{:ok, %Color.RGB{}}` on success, or

  * `{:error, %Color.UnknownWorkingSpaceError{}}` when `working_space`
    is not a known working space, or

  * `{:error, exception}` as for `convert/3`.

  ### Examples

      iex> {:ok, rgb} = Color.convert(%Color.SRGB{r: 1.0, g: 1.0, b: 1.0}, Color.RGB, :SRGB)
      iex> {Float.round(rgb.r, 3), Float.round(rgb.g, 3), Float.round(rgb.b, 3)}
      {1.0, 1.0, 1.0}

  Equivalent option-list form, which composes more cleanly with the
  rendering-intent options:

      iex> {:ok, rgb} = Color.convert(%Color.SRGB{r: 1.0, g: 1.0, b: 1.0},
      ...>                            Color.RGB, working_space: :SRGB)
      iex> {Float.round(rgb.r, 3), Float.round(rgb.g, 3), Float.round(rgb.b, 3)}
      {1.0, 1.0, 1.0}

  """
  @spec convert(input(), Color.RGB, Color.Types.working_space(), keyword()) :: result()
  def convert(color, target, working_space, options) when is_list(options) do
    do_convert(color, target, [{:working_space, working_space} | options])
  end

  def convert(_color, _target, _working_space, options) do
    Color.Options.not_a_keyword_list_error(options)
  end

  defp do_convert(color, target, options) do
    with {:ok, converter} <- converter(target, options),
         {:ok, color} <- new(color) do
      converter.(color)
    end
  end

  # Validates the target and every option, and looks up the working
  # space, before any color is converted. Returns a function that
  # converts one color struct, so `convert_many/3,4` does this once.
  defp converter(target, options) do
    with {:ok, working_space, intent, method, bpc} <- conversion_options(options) do
      target_converter(target, working_space, intent, method, bpc)
    end
  end

  defp target_converter(Color.RGB, nil, _intent, _method, _bpc) do
    {:error, %Color.MissingWorkingSpaceError{}}
  end

  defp target_converter(Color.RGB, working_space, intent, method, bpc) do
    with {:ok, info} <- Color.RGB.WorkingSpace.rgb_conversion_matrix(working_space) do
      {:ok, &convert_to_rgb(&1, working_space, info, intent, method, bpc)}
    end
  end

  defp target_converter(target, nil, intent, method, bpc) when target in @xyz_hub do
    {:ok, &convert_to_target(&1, target, intent, method, bpc)}
  end

  defp target_converter(target, working_space, _intent, _method, _bpc)
       when target in @xyz_hub do
    {:error,
     %Color.InvalidArgumentError{
       argument: :working_space,
       value: working_space,
       valid: "no working space for a #{inspect(target)} target"
     }}
  end

  defp target_converter(target, _working_space, _intent, _method, _bpc) do
    {:error, %Color.UnsupportedTargetError{target: target}}
  end

  defp conversion_options(options) do
    adaptation_methods = Color.ChromaticAdaptation.adaptation_methods()

    with :ok <- Color.Options.check_keys(options, @conversion_options),
         {:ok, intent} <- fetch_option(options, :intent, :relative_colorimetric, @intents),
         {:ok, bpc} <- fetch_option(options, :bpc, false, [true, false]),
         {:ok, method} <- fetch_option(options, :adaptation, :bradford, adaptation_methods) do
      {:ok, Keyword.get(options, :working_space), intent, method, bpc}
    end
  end

  defp fetch_option(options, key, default, valid) do
    value = Keyword.get(options, key, default)

    if value in valid do
      {:ok, value}
    else
      {:error, %Color.InvalidArgumentError{argument: key, value: value, valid: valid}}
    end
  end

  # A color already in the target space (already checked by `new/1`) is
  # returned unchanged instead of
  # being taken through XYZ and back, which would only add floating-point
  # error and renormalise its representation (the black of a CMYK color,
  # the hue of a gray, a YCbCr variant). Only the intent's gamut mapping
  # still applies.
  defp convert_to_target(%target{} = color, target, intent, _method, _bpc) do
    apply_intent_gamut(color, intent, target)
  end

  # Between two sRGB-based spaces, through sRGB alone. They share the
  # D65 white, so the XYZ path's adaptation would be an identity that
  # only adds floating-point error.
  defp convert_to_target(%source{} = color, target, intent, _method, _bpc)
       when source in @srgb_family and target in @srgb_family do
    with {:ok, srgb} <- to_srgb(color),
         {:ok, converted} <- from_srgb(srgb, target) do
      apply_intent_gamut(converted, intent, target)
    end
  end

  defp convert_to_target(color, target, intent, method, bpc) do
    with {:ok, xyz} <- source_xyz(color),
         {:ok, xyz} <- adapt_for(xyz, target, intent, method, bpc),
         {:ok, converted} <- target.from_xyz(xyz) do
      apply_intent_gamut(converted, intent, target)
    end
  end

  # The XYZ of a source color, which is an error when it is larger in
  # magnitude than any channel may be: a PQ signal near its peak or an
  # extreme CAM16 colorfulness decodes to light no target can hold
  # without its arithmetic overflowing.
  defp source_xyz(color) do
    with {:ok, %Color.XYZ{x: x, y: y, z: z} = xyz} <- struct_to_xyz(color) do
      if is_channel(x) and is_channel(y) and is_channel(z) do
        {:ok, xyz}
      else
        {:error,
         %Color.InvalidColorError{
           value: color,
           reason: "converts to XYZ larger in magnitude than #{Color.Guards.max_channel()}"
         }}
      end
    end
  end

  defp to_srgb(%Color.SRGB{} = srgb) do
    {:ok, srgb}
  end

  defp to_srgb(%space{} = color) do
    space.to_srgb(color)
  end

  defp from_srgb(srgb, Color.SRGB) do
    {:ok, srgb}
  end

  defp from_srgb(srgb, space) do
    space.from_srgb(srgb)
  end

  # The same for linear RGB, where the space is the working space.
  defp convert_to_rgb(
         %Color.RGB{working_space: working_space} = color,
         working_space,
         _info,
         intent,
         _method,
         _bpc
       ) do
    apply_intent_gamut_rgb(color, intent, working_space)
  end

  defp convert_to_rgb(color, working_space, info, intent, method, bpc) do
    with {:ok, xyz} <- source_xyz(color),
         {:ok, xyz} <-
           adapt_xyz(xyz, info.illuminant, info.observer_angle, intent, method, bpc),
         {:ok, converted} <- Color.RGB.from_xyz(xyz, working_space) do
      apply_intent_gamut_rgb(converted, intent, working_space)
    end
  end

  # Called from convert/3 for non-RGB targets.
  defp adapt_for(%Color.XYZ{} = xyz, target, intent, method, bpc) do
    case {intent, Map.get(@fixed_illuminant, target)} do
      {:absolute_colorimetric, _} ->
        {:ok, xyz}

      {_, nil} ->
        {:ok, xyz}

      {_, {illuminant, observer}} ->
        adapt_xyz(xyz, illuminant, observer, intent, method, bpc)
    end
  end

  defp adapt_xyz(xyz, _dest_illuminant, _dest_observer, :absolute_colorimetric, _method, _bpc) do
    {:ok, xyz}
  end

  defp adapt_xyz(xyz, dest_illuminant, dest_observer, _intent, method, bpc) do
    with {:ok, adapted} <-
           Color.XYZ.adapt(xyz, dest_illuminant, observer_angle: dest_observer, method: method) do
      {:ok, maybe_apply_bpc(adapted, bpc)}
    end
  end

  defp maybe_apply_bpc(xyz, true) do
    Color.XYZ.apply_bpc(xyz, 0.0, 0.0)
  end

  defp maybe_apply_bpc(xyz, false) do
    xyz
  end

  # For non-RGB targets: perceptual / saturation intents gamut-map
  # into sRGB as the de-facto display gamut.
  defp apply_intent_gamut(converted, intent, _target)
       when intent in [:relative_colorimetric, :absolute_colorimetric] do
    {:ok, converted}
  end

  defp apply_intent_gamut(converted, intent, target)
       when intent in [:perceptual, :saturation] do
    # For RGB-like targets we gamut-map directly into that target's
    # working space. For perceptual spaces (Lab, Oklch, etc.) we
    # leave the value unchanged — those spaces have no gamut.
    case target do
      Color.SRGB -> to_gamut_srgb(converted, :SRGB)
      Color.AdobeRGB -> to_gamut_srgb(converted, :Adobe)
      Color.AppleRGB -> to_gamut_srgb(converted, :Apple)
      Color.Rec2020 -> to_gamut_srgb(converted, :Rec2020)
      _ -> {:ok, converted}
    end
  end

  defp apply_intent_gamut_rgb(rgb, intent, _working_space)
       when intent in [:relative_colorimetric, :absolute_colorimetric] do
    {:ok, rgb}
  end

  defp apply_intent_gamut_rgb(rgb, intent, working_space)
       when intent in [:perceptual, :saturation] do
    Color.Gamut.to_linear_gamut(rgb, working_space, method: :oklch)
  end

  defp to_gamut_srgb(converted, working_space) do
    Color.Gamut.to_gamut(converted, working_space, method: :oklch)
  end

  @doc """
  Converts any supported color to `Color.XYZ`.

  ### Arguments

  * `color` is any supported color struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}`, or

  * `{:error, %Color.InvalidColorError{}}` when `color` is not a
    supported color struct. Use `convert/2` to convert a hex string,
    CSS name or list, or

  * `{:error, exception}` when a channel, the alpha or a parameter of
    the struct is not valid, as `convert/2` checks it, or the color
    converts to XYZ larger in magnitude than any channel may be.

  ### Examples

      iex> {:ok, xyz} = Color.to_xyz(%Color.SRGB{r: 1.0, g: 1.0, b: 1.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9505, 1.0, 1.0888}

      iex> {:error, %Color.InvalidColorError{}} = Color.to_xyz("red")

  """
  @spec to_xyz(term()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%struct{} = color) when struct in @xyz_hub or struct == Color.RGB do
    with {:ok, color} <- Color.Validation.validate_struct(color) do
      source_xyz(color)
    end
  end

  def to_xyz(other) do
    {:error, %Color.InvalidColorError{value: other, reason: "expected a supported color struct"}}
  end

  # The conversion of a struct already checked by `new/1` or `to_xyz/1`.
  defp struct_to_xyz(%Color.XYZ{} = xyz) do
    {:ok, xyz}
  end

  defp struct_to_xyz(%Color.XyY{} = c) do
    Color.XyY.to_xyz(c)
  end

  defp struct_to_xyz(%Color.Lab{} = c) do
    Color.Lab.to_xyz(c)
  end

  defp struct_to_xyz(%Color.LCHab{} = c) do
    Color.LCHab.to_xyz(c)
  end

  defp struct_to_xyz(%Color.Luv{} = c) do
    Color.Luv.to_xyz(c)
  end

  defp struct_to_xyz(%Color.LCHuv{} = c) do
    Color.LCHuv.to_xyz(c)
  end

  defp struct_to_xyz(%Color.Oklab{} = c) do
    Color.Oklab.to_xyz(c)
  end

  defp struct_to_xyz(%Color.Oklch{} = c) do
    Color.Oklch.to_xyz(c)
  end

  defp struct_to_xyz(%Color.HSLuv{} = c) do
    Color.HSLuv.to_xyz(c)
  end

  defp struct_to_xyz(%Color.HPLuv{} = c) do
    Color.HPLuv.to_xyz(c)
  end

  defp struct_to_xyz(%Color.CMYK{} = c) do
    Color.CMYK.to_xyz(c)
  end

  defp struct_to_xyz(%Color.YCbCr{} = c) do
    Color.YCbCr.to_xyz(c)
  end

  defp struct_to_xyz(%Color.JzAzBz{} = c) do
    Color.JzAzBz.to_xyz(c)
  end

  defp struct_to_xyz(%Color.ICtCp{} = c) do
    Color.ICtCp.to_xyz(c)
  end

  defp struct_to_xyz(%Color.IPT{} = c) do
    Color.IPT.to_xyz(c)
  end

  defp struct_to_xyz(%Color.CAM16UCS{} = c) do
    Color.CAM16UCS.to_xyz(c)
  end

  defp struct_to_xyz(%Color.SRGB{} = c) do
    Color.SRGB.to_xyz(c)
  end

  defp struct_to_xyz(%Color.AdobeRGB{} = c) do
    Color.AdobeRGB.to_xyz(c)
  end

  defp struct_to_xyz(%Color.AppleRGB{} = c) do
    Color.AppleRGB.to_xyz(c)
  end

  defp struct_to_xyz(%Color.Rec2020{} = c) do
    Color.Rec2020.to_xyz(c)
  end

  defp struct_to_xyz(%Color.RGB{} = c) do
    Color.RGB.to_xyz(c)
  end

  defp struct_to_xyz(%Color.HSL{} = c) do
    Color.HSL.to_xyz(c)
  end

  defp struct_to_xyz(%Color.HSV{} = c) do
    Color.HSV.to_xyz(c)
  end

  @doc """
  Converts a list (or stream) of colors to the same target space.

  This is the batch equivalent of `convert/2,3,4`. It is useful when
  you have many colors heading to the same destination — for example
  every pixel in a row, or every entry in a palette — and you want to
  amortise the per-call setup over the whole list.

  The implementation:

  * Looks up the target's working-space matrix and chromatic
    adaptation matrix once.

  * Iterates the input list with a single fold, calling the
    underlying space's `from_xyz/1` for each element.

  * Halts at the first `{:error, _}` and returns it.

  ### Arguments

  * `colors` is a list, stream, or any other enumerable of inputs
    accepted by `new/1`.

  * `target` is the target color space module (or `Color.RGB`).

  * `options` is a keyword list.

  ### Options

  * Takes the options of `convert/3`. For a `Color.RGB` target pass
    `:working_space`, or use the `convert_many/4` form.

  ### Returns

  * `{:ok, [color, ...]}` with one entry per input, or

  * `{:error, %Color.InvalidArgumentError{}}` when `colors` is not
    enumerable or is an improper list, or an option is invalid, as for
    `convert/3`. Options
    are checked before any color is converted, even for an empty
    list, or

  * `{:error, exception}` for the first input that cannot be
    converted.

  ### Examples

      iex> {:ok, [a, b, c]} = Color.convert_many(["red", "green", "blue"], Color.Lab)
      iex> {Float.round(a.l, 1), Float.round(b.l, 1), Float.round(c.l, 1)}
      {53.2, 46.2, 32.3}

      iex> {:ok, list} = Color.convert_many([[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]],
      ...>                                  Color.Oklab)
      iex> length(list)
      3

      iex> {:ok, []} = Color.convert_many([], Color.Lab)

  """
  @spec convert_many(Enumerable.t(), target(), Color.Types.working_space() | keyword()) ::
          {:ok, [t()]} | {:error, Exception.t()}
  def convert_many(colors, target, options \\ [])

  def convert_many(colors, Color.RGB, working_space) when is_atom(working_space) do
    do_convert_many(colors, Color.RGB, working_space: working_space)
  end

  def convert_many(colors, target, options) when is_list(options) do
    do_convert_many(colors, target, options)
  end

  def convert_many(_colors, _target, options) do
    Color.Options.not_a_keyword_list_error(options)
  end

  @doc """
  Converts a list of colors to a `Color.RGB` target in the named
  working space, with rendering-intent options.

  ### Arguments

  * `colors` is an enumerable of inputs accepted by `new/1`.

  * `target` must be `Color.RGB`.

  * `working_space` is the working-space atom.

  * `options` is a keyword list.

  ### Options

  * Takes the `:intent`, `:bpc` and `:adaptation` options of
    `convert/3`.

  ### Returns

  * `{:ok, [%Color.RGB{}, ...]}` on success, or

  * `{:error, exception}` as for `convert_many/3`.

  ### Example

      iex> {:ok, list} = Color.convert_many(["red", "green", "blue"], Color.RGB, :SRGB)
      iex> Enum.all?(list, &match?(%Color.RGB{working_space: :SRGB}, &1))
      true

  """
  @spec convert_many(Enumerable.t(), Color.RGB, Color.Types.working_space(), keyword()) ::
          {:ok, [Color.RGB.t()]} | {:error, Exception.t()}
  def convert_many(colors, target, working_space, options) when is_list(options) do
    do_convert_many(colors, target, [{:working_space, working_space} | options])
  end

  def convert_many(_colors, _target, _working_space, options) do
    Color.Options.not_a_keyword_list_error(options)
  end

  defp do_convert_many(colors, target, options) do
    with {:ok, converter} <- converter(target, options),
         :ok <- check_enumerable(colors) do
      map_while_ok(colors, &new_and_convert(&1, converter))
    end
  end

  defp new_and_convert(input, converter) do
    with {:ok, color} <- new(input) do
      converter.(color)
    end
  end

  defp check_enumerable(colors) when is_list(colors) do
    check_proper_list(colors)
  end

  # `Enumerable` is implemented for every function, and enumerates
  # only one of arity 2.
  defp check_enumerable(colors) when is_function(colors) and not is_function(colors, 2) do
    not_enumerable(colors)
  end

  defp check_enumerable(colors) do
    if is_nil(Enumerable.impl_for(colors)) do
      not_enumerable(colors)
    else
      :ok
    end
  end

  defp not_enumerable(colors) do
    {:error,
     %Color.InvalidArgumentError{
       argument: :colors,
       value: colors,
       valid: "a list or other enumerable"
     }}
  end

  # Applies `function` to each element, collecting the `{:ok, value}`
  # results in order and stopping at the first `{:error, exception}`.
  defp map_while_ok(enumerable, function) do
    result =
      Enum.reduce_while(enumerable, {:ok, []}, fn element, {:ok, acc} ->
        collect_ok(function.(element), acc)
      end)

    case result do
      {:ok, values} -> {:ok, Enum.reverse(values)}
      {:error, _exception} = error -> error
    end
  end

  defp collect_ok({:ok, value}, acc) do
    {:cont, {:ok, [value | acc]}}
  end

  defp collect_ok({:error, _exception} = error, _acc) do
    {:halt, error}
  end

  @doc """
  Pre-multiplies a color's channels by its alpha.

  Only supported for RGB-tuple color spaces (`Color.SRGB`,
  `Color.AdobeRGB`, `Color.RGB`) since pre-multiplication is not
  meaningful for opponent or cylindrical spaces. A color with `nil`
  alpha is treated as fully opaque (`alpha = 1.0`) and is returned
  unchanged.

  ### Arguments

  * `color` is an RGB-tuple color struct.

  ### Returns

  * A new color struct of the same type with pre-multiplied channels.

  ### Examples

      iex> Color.premultiply(%Color.SRGB{r: 1.0, g: 0.5, b: 0.25, alpha: 0.5})
      %Color.SRGB{r: 0.5, g: 0.25, b: 0.125, alpha: 0.5}

      iex> Color.premultiply(%Color.SRGB{r: 1.0, g: 0.5, b: 0.25})
      %Color.SRGB{r: 1.0, g: 0.5, b: 0.25, alpha: nil}

  """
  @spec premultiply(
          Color.SRGB.t()
          | Color.AdobeRGB.t()
          | Color.AppleRGB.t()
          | Color.Rec2020.t()
          | Color.RGB.t()
        ) ::
          Color.SRGB.t()
          | Color.AdobeRGB.t()
          | Color.AppleRGB.t()
          | Color.Rec2020.t()
          | Color.RGB.t()
  def premultiply(%Color.SRGB{alpha: nil} = c) do
    c
  end

  def premultiply(%Color.SRGB{alpha: a} = c) do
    %{c | r: c.r * a, g: c.g * a, b: c.b * a}
  end

  def premultiply(%Color.AdobeRGB{alpha: nil} = c) do
    c
  end

  def premultiply(%Color.AdobeRGB{alpha: a} = c) do
    %{c | r: c.r * a, g: c.g * a, b: c.b * a}
  end

  def premultiply(%Color.AppleRGB{alpha: nil} = c) do
    c
  end

  def premultiply(%Color.AppleRGB{alpha: a} = c) do
    %{c | r: c.r * a, g: c.g * a, b: c.b * a}
  end

  def premultiply(%Color.Rec2020{alpha: nil} = c) do
    c
  end

  def premultiply(%Color.Rec2020{alpha: a} = c) do
    %{c | r: c.r * a, g: c.g * a, b: c.b * a}
  end

  def premultiply(%Color.RGB{alpha: nil} = c) do
    c
  end

  def premultiply(%Color.RGB{alpha: a} = c) do
    %{c | r: c.r * a, g: c.g * a, b: c.b * a}
  end

  def premultiply(%struct{}) do
    raise ArgumentError,
          "premultiply/1 is only supported for Color.SRGB, Color.AdobeRGB, " <>
            "Color.AppleRGB, Color.Rec2020 and Color.RGB (linear). " <>
            "Got #{inspect(struct)}."
  end

  @doc """
  Inverts `premultiply/1`. A color with `nil` alpha is returned
  unchanged; a color with `alpha = 0.0` is returned unchanged (the
  original channels are unrecoverable and the alpha is authoritative).

  ### Arguments

  * `color` is an RGB-tuple color struct.

  ### Returns

  * A new color struct of the same type with un-pre-multiplied channels.

  ### Examples

      iex> Color.unpremultiply(%Color.SRGB{r: 0.5, g: 0.25, b: 0.125, alpha: 0.5})
      %Color.SRGB{r: 1.0, g: 0.5, b: 0.25, alpha: 0.5}

      iex> Color.unpremultiply(%Color.SRGB{r: 0.0, g: 0.0, b: 0.0, alpha: 0.0})
      %Color.SRGB{r: 0.0, g: 0.0, b: 0.0, alpha: 0.0}

  """
  @spec unpremultiply(
          Color.SRGB.t()
          | Color.AdobeRGB.t()
          | Color.AppleRGB.t()
          | Color.Rec2020.t()
          | Color.RGB.t()
        ) ::
          Color.SRGB.t()
          | Color.AdobeRGB.t()
          | Color.AppleRGB.t()
          | Color.Rec2020.t()
          | Color.RGB.t()
  def unpremultiply(%Color.SRGB{alpha: nil} = c) do
    c
  end

  def unpremultiply(%Color.SRGB{alpha: a} = c) when a == 0 do
    c
  end

  def unpremultiply(%Color.SRGB{alpha: a} = c) do
    %{c | r: c.r / a, g: c.g / a, b: c.b / a}
  end

  def unpremultiply(%Color.AdobeRGB{alpha: nil} = c) do
    c
  end

  def unpremultiply(%Color.AdobeRGB{alpha: a} = c) when a == 0 do
    c
  end

  def unpremultiply(%Color.AdobeRGB{alpha: a} = c) do
    %{c | r: c.r / a, g: c.g / a, b: c.b / a}
  end

  def unpremultiply(%Color.AppleRGB{alpha: nil} = c) do
    c
  end

  def unpremultiply(%Color.AppleRGB{alpha: a} = c) when a == 0 do
    c
  end

  def unpremultiply(%Color.AppleRGB{alpha: a} = c) do
    %{c | r: c.r / a, g: c.g / a, b: c.b / a}
  end

  def unpremultiply(%Color.Rec2020{alpha: nil} = c) do
    c
  end

  def unpremultiply(%Color.Rec2020{alpha: a} = c) when a == 0 do
    c
  end

  def unpremultiply(%Color.Rec2020{alpha: a} = c) do
    %{c | r: c.r / a, g: c.g / a, b: c.b / a}
  end

  def unpremultiply(%Color.RGB{alpha: nil} = c) do
    c
  end

  def unpremultiply(%Color.RGB{alpha: a} = c) when a == 0 do
    c
  end

  def unpremultiply(%Color.RGB{alpha: a} = c) do
    %{c | r: c.r / a, g: c.g / a, b: c.b / a}
  end

  def unpremultiply(%struct{}) do
    raise ArgumentError,
          "unpremultiply/1 is only supported for Color.SRGB, Color.AdobeRGB, " <>
            "Color.AppleRGB, Color.Rec2020 and Color.RGB (linear). " <>
            "Got #{inspect(struct)}."
  end

  # ---- migration helpers for Image.Color swap ------------------------------

  @doc """
  Compile-time guard that returns `true` when `value` has a shape
  that might be a color. The guard does a cheap structural check:

  * any struct (tight coupling to the `@color_structs` list is not
    possible in a `defguard` because `is_struct/2` only accepts a
    literal module).

  * a list of 3, 4 or 5 numbers — matches bare sRGB / CMYK lists.

  * a binary (hex or CSS name).

  * a non-boolean atom (CSS name).

  For a strict check that the value is actually recognised, call
  `Color.color?/1`.

  ### Arguments

  * `value` is anything.

  ### Returns

  * `true` when `value` has the shape of a color, otherwise `false`.

  ### Examples

      iex> Color.is_color([1.0, 0.5, 0.0])
      true

      iex> Color.is_color("#ff0000")
      true

      iex> Color.is_color(:red)
      true

      iex> Color.is_color(42)
      false

  """
  defguard is_color(value)
           when is_struct(value) or
                  (is_list(value) and
                     (length(value) == 3 or length(value) == 4 or length(value) == 5)) or
                  is_binary(value) or
                  (is_atom(value) and value not in [nil, true, false])

  @doc """
  Returns `true` when `value` can be built into a color by
  `Color.new/1`, and `false` otherwise.

  This is a stricter, runtime version of `is_color/1`. It fully
  parses hex strings and looks up CSS names, so an unknown name
  returns `false`.

  ### Arguments

  * `value` is anything accepted by `new/1`.

  ### Returns

  * `true` when `Color.new/1` would succeed, otherwise `false`.

  ### Examples

      iex> Color.color?("red")
      true

      iex> Color.color?("#ff0000")
      true

      iex> Color.color?([255, 128, 0])
      true

      iex> Color.color?([1.0, 0, 0])   # mixed integers and floats
      false

      iex> Color.color?("notacolor")
      false

      iex> Color.color?(42)
      false

  """
  @spec color?(any()) :: boolean()
  def color?(value) do
    case new(value) do
      {:ok, _} -> true
      {:error, _} -> false
    end
  end

  @doc """
  Compile-time guard that returns `true` when `value` looks like it
  could be a CSS named color — that is, an atom or a binary. The
  guard does not check that the name is actually in the lookup table;
  for that use `Color.css_name?/1`.

  ### Arguments

  * `value` is anything.

  ### Returns

  * `true` when `value` is a non-boolean atom or a binary, otherwise
    `false`.

  ### Examples

      iex> Color.is_css_name("red")
      true

      iex> Color.is_css_name(:misty_rose)
      true

      iex> Color.is_css_name(123)
      false

  """
  defguard is_css_name(value)
           when is_binary(value) or
                  (is_atom(value) and value not in [nil, true, false])

  @doc """
  Returns `true` when `value` is actually a known CSS named color.
  Accepts atoms or strings; ignores underscores, hyphens, whitespace
  and case, so `:misty_rose`, `"Misty Rose"` and `"MistyRose"` all
  resolve to the same entry.

  ### Arguments

  * `value` is an atom or string.

  ### Returns

  * `true` when `value` names a CSS color, otherwise `false`.

  ### Examples

      iex> Color.css_name?("rebeccapurple")
      true

      iex> Color.css_name?(:misty_rose)
      true

      iex> Color.css_name?("notacolor")
      false

      iex> Color.css_name?(nil)
      false

  """
  @spec css_name?(any()) :: boolean()
  def css_name?(value) when is_atom(value) and value not in [nil, true, false] do
    Color.CSS.Names.known?(value)
  end

  def css_name?(value) when is_binary(value) do
    Color.CSS.Names.known?(value)
  end

  def css_name?(_other) do
    false
  end

  @doc """
  Validates a transparency value from the union of forms used by
  `Image.Color` and its callers, returning an alpha as a float in
  `[0.0, 1.0]`.

  Accepts:

  * `:transparent` / `:none` → `0.0` (fully transparent).

  * `:opaque` → `1.0` (fully opaque).

  * an integer in `0..255` — scaled by `1/255`.

  * a float in `[0.0, 1.0]` — returned unchanged.

  ### Arguments

  * `value` is any of the above.

  ### Returns

  * `{:ok, float}` in `[0.0, 1.0]`.

  * `{:error, %Color.InvalidComponentError{}}` otherwise.

  ### Examples

      iex> Color.validate_transparency(:transparent)
      {:ok, 0.0}

      iex> Color.validate_transparency(:opaque)
      {:ok, 1.0}

      iex> Color.validate_transparency(128)
      {:ok, 0.5019607843137255}

      iex> Color.validate_transparency(0.75)
      {:ok, 0.75}

      iex> {:error, %Color.InvalidComponentError{}} = Color.validate_transparency(:maybe)

      iex> {:error, %Color.InvalidComponentError{}} = Color.validate_transparency(300)

  """
  @spec validate_transparency(any()) :: {:ok, float()} | {:error, Exception.t()}
  def validate_transparency(:transparent) do
    {:ok, 0.0}
  end

  def validate_transparency(:none) do
    {:ok, 0.0}
  end

  def validate_transparency(:opaque) do
    {:ok, 1.0}
  end

  def validate_transparency(int) when is_integer(int) and int in 0..255 do
    {:ok, int / 255}
  end

  def validate_transparency(float) when is_float(float) and float >= 0.0 and float <= 1.0 do
    {:ok, float}
  end

  def validate_transparency(other) do
    {:error,
     %Color.InvalidComponentError{
       space: "alpha",
       value: other,
       range: {0.0, 1.0},
       reason: :out_of_range
     }}
  end

  @doc """
  Returns the WCAG 2.x relative luminance of a color — the CIE `Y`
  component of its linear sRGB, on the `[0, 1]` scale.

  This is a convenience delegate to
  `Color.Contrast.relative_luminance/1`, exposed at the top level for
  discoverability since it's used all over the place (perceptual
  sort, accessibility checks, threshold-based luminance picking,
  HDR tone mapping, etc.).

  ### Arguments

  * `color` is anything accepted by `new/1`.

  ### Returns

  * A float in `[0, 1]`.

  ### Examples

      iex> Color.luminance("white")
      1.0

      iex> Color.luminance("black")
      0.0

      iex> Float.round(Color.luminance("red"), 4)
      0.2126

  """
  @spec luminance(input()) :: float()
  def luminance(color) do
    Color.Contrast.relative_luminance(color)
  end

  @doc """
  Alias for `luminance/1`. Returns the WCAG 2.x relative luminance of
  a color, the same value `Color.Contrast.relative_luminance/1`
  computes. The longer name is the canonical one because the bare
  `luminance` is ambiguous between absolute photometric luminance,
  perceived lightness, and the WCAG definition.

  ### Arguments

  * `color` is any input accepted by `new/1`.

  ### Returns

  * The relative luminance as a float in `[0.0, 1.0]`.

  ### Examples

      iex> Color.relative_luminance("white")
      1.0

      iex> Color.relative_luminance("black")
      0.0

  """
  @spec relative_luminance(input()) :: float()
  def relative_luminance(color) do
    Color.Contrast.relative_luminance(color)
  end

  @doc """
  Serialises a color to a CSS Color Module Level 4 string.

  Accepts any input that `Color.new/1` accepts — a color struct, a
  bare list, a hex string, a CSS named color, or an atom. String and
  list inputs are normalised to the appropriate colour space first.

  The default serialiser form follows the resulting struct type:

  * `Color.SRGB` → `rgb(r g b / a)`

  * `Color.HSL` → `hsl(h s% l% / a)`

  * `Color.Lab` → `lab(L% a b / a)`, adapted to the D50 white CSS
    defines `lab()` against when the struct has another white (the
    struct's default is D65)

  * `Color.LCHab` → `lch(L% C h / a)`, adapted to D50 likewise

  * `Color.Oklab` → `oklab(L% a b / a)`

  * `Color.Oklch` → `oklch(L% C h / a)`

  * `Color.XYZ` → `color(xyz-d65 X Y Z / a)`, or `xyz-d50` for a
    D50-tagged struct; any other white is adapted to D65

  * `Color.AdobeRGB` → `color(a98-rgb r g b / a)`

  * `Color.Rec2020` → `color(rec2020 r g b / a)`, with the channels
    re-encoded from the BT.2020 curve to the 2.4 gamma CSS uses

  * `Color.RGB` → `color(srgb-linear …)` for `:SRGB`, and
    `color(display-p3 …)`, `color(rec2020 …)`, `color(prophoto-rgb …)`
    or `color(a98-rgb …)` with the channels gamma-encoded as CSS
    writes them for `:P3_D65`, `:Rec2020`, `:ProPhoto` and `:Adobe`.
    Any other working space is written as `color(xyz-d65 …)`.

  * Any other supported colour space is converted to `Color.SRGB`
    first and emitted as `rgb(…)`.

  ### Arguments

  * `color` is any input accepted by `new/1`.

  * `options` is a keyword list.

  ### Options

  * `:as` converts the colour and writes it in another form: `:rgb`,
    `:hex`, `:hsl`, `:lab`, `:lch`, `:oklab`, `:oklch` or `:color`.
    `:color` keeps a colour that is already written as `color()` and
    writes any other as `color(srgb …)`.

  ### Returns

  * `{:ok, string}`, or

  * `{:error, %Color.InvalidArgumentError{}}` for an unknown option or
    an `:as` value that is not one of the forms above, or

  * `{:error, exception}` where `exception` is a typed error struct
    when the colour is invalid.

  ### Examples

      iex> Color.to_css("#ff0000")
      {:ok, "rgb(255 0 0)"}

      iex> Color.to_css(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.5})
      {:ok, "rgb(255 0 0 / 0.5)"}

      iex> Color.to_css("rebeccapurple")
      {:ok, "rgb(102 51 153)"}

      iex> Color.to_css(%Color.Lab{l: 50.0, a: 40.0, b: 30.0, illuminant: :D50})
      {:ok, "lab(50% 40 30)"}

      iex> Color.to_css(%Color.Oklch{l: 0.7, c: 0.15, h: 180.0})
      {:ok, "oklch(70% 0.15 180)"}

      iex> Color.to_css(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0}, as: :hex)
      {:ok, "#ff0000"}

      iex> Color.to_css("red", as: :oklch)
      {:ok, "oklch(62.7955% 0.2577 29.2339)"}

      iex> {:error, %Color.InvalidArgumentError{argument: :as}} = Color.to_css("red", as: :bogus)

  """
  @spec to_css(input(), keyword()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_css(color, options \\ []) do
    with {:ok, struct} <- new(color) do
      Color.CSS.serialise(struct, options)
    end
  end

  @doc """
  Same as `to_css/2` but raises a typed exception on invalid input.

  ### Arguments

  * `color` is any input accepted by `new/1`.

  * `options` is a keyword list.

  ### Options

  * Takes the options of `to_css/2`.

  ### Returns

  * The string `to_css/2` returns in an `:ok` tuple. Raises the
    exception `to_css/2` returns in an `:error` tuple.

  ### Example

      iex> Color.to_css!("#ff0000")
      "rgb(255 0 0)"

  """
  @spec to_css!(input(), keyword()) :: String.t()
  def to_css!(color, options \\ []) do
    case to_css(color, options) do
      {:ok, css} -> css
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Serialises a color to a hex string, converting it to sRGB first if
  necessary.

  Accepts any input that `Color.new/1` accepts. The output form
  follows the sRGB alpha: opaque colours return `#rrggbb`, translucent
  colours return `#rrggbbaa`.

  ### Arguments

  * `color` is any input accepted by `new/1`.

  ### Returns

  * `{:ok, string}` where the string starts with `#`, or

  * `{:error, exception}` where `exception` is a typed error struct.

  ### Examples

      iex> Color.to_hex(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0})
      {:ok, "#ff0000"}

      iex> Color.to_hex("rebeccapurple")
      {:ok, "#663399"}

      iex> Color.to_hex(%Color.Lab{l: 53.2408, a: 80.0925, b: 67.2032})
      {:ok, "#ff0000"}

      iex> Color.to_hex(%Color.Oklch{l: 0.7, c: 0.15, h: 30.0})
      {:ok, "#ed7665"}

      iex> Color.to_hex(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.5})
      {:ok, "#ff000080"}

  """
  @spec to_hex(input()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_hex(color) do
    with {:ok, source} <- new(color),
         {:ok, srgb} <- convert(source, Color.SRGB) do
      {:ok, Color.SRGB.to_hex(srgb)}
    end
  end

  @doc """
  Same as `to_hex/1` but raises a typed exception on invalid input.

  ### Arguments

  * `color` is any input accepted by `new/1`.

  ### Returns

  * The string `to_hex/1` returns in an `:ok` tuple. Raises the
    exception `to_hex/1` returns in an `:error` tuple.

  ### Example

      iex> Color.to_hex!("rebeccapurple")
      "#663399"

  """
  @spec to_hex!(input()) :: String.t()
  def to_hex!(color) do
    case to_hex(color) do
      {:ok, hex} -> hex
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Serialises a colour as an ANSI SGR escape sequence for terminal
  output.

  Accepts any input `Color.new/1` accepts and delegates to
  `Color.ANSI.to_string/2`.

  ### Arguments

  * `color` is any input accepted by `new/1`.

  * `options` is a keyword list.

  ### Options

  * `:mode` is `:truecolor` (default), `:ansi256` or `:ansi16`.

  * `:layer` is `:foreground` (default) or `:background`.

  See `Color.ANSI.to_string/2`.

  ### Returns

  * `{:ok, string}` carrying the escape sequence, or

  * `{:error, %Color.InvalidArgumentError{}}` for an unknown option,
    `:mode` or `:layer`, or

  * `{:error, exception}` where `exception` is a typed error struct
    when the colour is invalid.

  ### Examples

      iex> Color.to_ansi("red")
      {:ok, "\\e[38;2;255;0;0m"}

      iex> Color.to_ansi("red", mode: :ansi256)
      {:ok, "\\e[38;5;196m"}

      iex> Color.to_ansi("red", mode: :ansi16)
      {:ok, "\\e[91m"}

      iex> Color.to_ansi("red", layer: :background)
      {:ok, "\\e[48;2;255;0;0m"}

      iex> Color.to_ansi(%Color.Lab{l: 53.2408, a: 80.0925, b: 67.2032})
      {:ok, "\\e[38;2;255;0;0m"}

      iex> {:error, %Color.InvalidArgumentError{argument: :mode}} = Color.to_ansi("red", mode: :bogus)

  """
  @spec to_ansi(input(), keyword()) :: {:ok, String.t()} | {:error, Exception.t()}
  def to_ansi(color, options \\ []) do
    Color.ANSI.escape(color, options)
  end

  @doc """
  Same as `to_ansi/2` but raises a typed exception on invalid input.

  ### Arguments

  * `color` is any input accepted by `new/1`.

  * `options` is a keyword list.

  ### Options

  * Takes the options of `to_ansi/2`.

  ### Returns

  * The string `to_ansi/2` returns in an `:ok` tuple. Raises the
    exception `to_ansi/2` returns in an `:error` tuple.

  ### Example

      iex> Color.to_ansi!("red")
      "\\e[38;2;255;0;0m"

  """
  @spec to_ansi!(input(), keyword()) :: String.t()
  def to_ansi!(color, options \\ []) do
    case to_ansi(color, options) do
      {:ok, ansi} -> ansi
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Sorts a list of colors by a perceptual criterion.

  ### Arguments

  * `colors` is a list of anything accepted by `new/1`.

  * `options` is a keyword list.

  ### Options

  * `:by` selects the sort key. One of:

    * `:luminance` — WCAG relative luminance (default, dark → light).

    * `:lightness` — CIE Lab `L*` (dark → light).

    * `:oklab_l` — Oklab `L` (dark → light).

    * `:chroma` — CIELCh `C*` (grey → saturated).

    * `:oklch_c` — Oklch `C` (grey → saturated).

    * `:hue` — CIELCh hue in degrees (red → red, around the wheel).

    * `:oklch_h` — Oklch hue in degrees.

    * `:hlv` — the HLV hue/luminance/value bucketing from
      https://www.alanzucconi.com/2015/09/30/colour-sorting/ (good
      for palette display).

    * A 1-arity function that maps a color struct to a comparable
      sort key.

  * `:order` — `:asc` (default) or `:desc`.

  ### Returns

  * `{:ok, sorted_colors}` with each element as a `Color.SRGB` struct, or

  * `{:error, %Color.UnknownSortKeyError{}}` when `:by` is not a known
    key or a 1-arity function, or

  * `{:error, %Color.InvalidArgumentError{}}` when `colors` is not a
    proper list, `:order` is not `:asc` or `:desc`, `options` is not a
    keyword list or holds a key other than `:by` and `:order`, or

  * `{:error, exception}` when a color cannot be parsed.

  ### Examples

      iex> {:ok, sorted} = Color.sort(["white", "black", "#888"], by: :luminance)
      iex> Enum.map(sorted, &Color.SRGB.to_hex/1)
      ["#000000", "#888888", "#ffffff"]

      iex> {:ok, sorted} = Color.sort(["red", "green", "blue"], by: :hue)
      iex> Enum.map(sorted, &Color.SRGB.to_hex/1) |> length()
      3

      iex> {:error, %Color.UnknownSortKeyError{key: :brightness}} =
      ...>   Color.sort(["red", "green"], by: :brightness)

  """
  @spec sort([input()], keyword()) :: {:ok, [Color.SRGB.t()]} | {:error, Exception.t()}
  def sort(colors, options \\ [])

  def sort(colors, options) when is_list(colors) do
    with :ok <- check_proper_list(colors),
         :ok <- Color.Options.check_keys(options, @sort_options),
         order = Keyword.get(options, :order, :asc),
         {:ok, key} <- fetch_sort_key(Keyword.get(options, :by, :luminance)),
         :ok <- check_sort_order(order),
         {:ok, srgbs} <- normalise_sort_inputs(colors) do
      {:ok, Enum.sort_by(srgbs, key, order)}
    end
  end

  def sort(colors, _options) do
    {:error,
     %Color.InvalidArgumentError{argument: :colors, value: colors, valid: "a list of colors"}}
  end

  defp check_proper_list(colors) do
    if List.improper?(colors) do
      {:error,
       %Color.InvalidArgumentError{
         argument: :colors,
         value: colors,
         valid: "a proper list of colors"
       }}
    else
      :ok
    end
  end

  defp normalise_sort_inputs(colors) do
    map_while_ok(colors, &convert(&1, Color.SRGB))
  end

  defp sort_key(:luminance) do
    &Color.Contrast.relative_luminance/1
  end

  defp sort_key(:lightness) do
    fn c ->
      {:ok, lab} = convert(c, Color.Lab)
      lab.l
    end
  end

  defp sort_key(:oklab_l) do
    fn c ->
      {:ok, ok} = convert(c, Color.Oklab)
      ok.l
    end
  end

  defp sort_key(:chroma) do
    fn c ->
      {:ok, lch} = convert(c, Color.LCHab)
      lch.c
    end
  end

  defp sort_key(:oklch_c) do
    fn c ->
      {:ok, oklch} = convert(c, Color.Oklch)
      oklch.c
    end
  end

  defp sort_key(:hue) do
    fn c ->
      {:ok, lch} = convert(c, Color.LCHab)
      lch.h
    end
  end

  defp sort_key(:oklch_h) do
    fn c ->
      {:ok, oklch} = convert(c, Color.Oklch)
      oklch.h
    end
  end

  # Zucconi's HLV bucket sort — rounds hue/lightness/value into coarse
  # buckets so colors cluster into visually-related groups.
  defp sort_key(:hlv) do
    fn c ->
      reps = 8

      {:ok, hsv} = convert(c, Color.HSV)
      lum = :math.sqrt(0.241 * c.r + 0.691 * c.g + 0.068 * c.b)
      h2 = trunc(hsv.h * reps)
      lum2 = trunc(lum * reps)
      v2 = trunc(hsv.v * reps)

      # Reverse the value within odd hue buckets so the sort
      # alternates direction — this is the trick that turns the
      # sequence into a pleasing perceptual gradient.
      lum2 =
        if rem(h2, 2) == 1 do
          reps - lum2
        else
          lum2
        end

      v2 =
        if rem(h2, 2) == 1 do
          reps - v2
        else
          v2
        end

      {h2, lum2, v2}
    end
  end

  defp fetch_sort_key(function) when is_function(function, 1) do
    {:ok, function}
  end

  defp fetch_sort_key(key) when key in @sort_keys do
    {:ok, sort_key(key)}
  end

  defp fetch_sort_key(key) do
    {:error, %Color.UnknownSortKeyError{key: key, valid: @sort_keys}}
  end

  defp check_sort_order(order) when order in [:asc, :desc] do
    :ok
  end

  defp check_sort_order(order) do
    {:error, %Color.InvalidArgumentError{argument: :order, value: order, valid: [:asc, :desc]}}
  end
end
