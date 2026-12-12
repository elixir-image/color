# Color

[![Hex.pm](https://img.shields.io/hexpm/v/color.svg)](https://hex.pm/packages/color)
[![Hex Docs](https://img.shields.io/badge/hex-docs-lightgreen.svg)](https://hexdocs.pm/color)
[![CI](https://github.com/elixir-image/color/actions/workflows/ci.yml/badge.svg)](https://github.com/elixir-image/color/actions/workflows/ci.yml)
[![License](https://img.shields.io/hexpm/l/color.svg)](https://github.com/elixir-image/color/blob/main/LICENSE.md)

A comprehensive Elixir library for representing, converting, and analysing color, with no runtime dependencies.

`Color` covers the CIE color spaces, the modern perceptual spaces (Oklab, JzAzBz, ICtCp, IPT, CAM16-UCS), the standard RGB working spaces (sRGB, Adobe RGB, Display P3, Rec. 709, Rec. 2020, ProPhoto, …), the non-linear UI spaces (HSL, HSV, HSLuv, HPLuv), CMYK, YCbCr (BT.601 / 709 / 2020) and the spectral pipeline (CIE 1931 and 1964 standard observers, illuminants, reflectance integration). Conversions are based on the canonical formulas published by [Bruce Lindbloom](http://www.brucelindbloom.com/).

Beyond conversions, the library provides chromatic adaptation (Bradford, von Kries, CAT02, …), four ΔE color-difference metrics (CIE76, CIE94, CIEDE2000, CMC l:c), WCAG and APCA contrast, gamut checking and CSS Color 4 perceptual gamut mapping, color mixing and gradient generation, harmonies, color temperature, blend modes, CSS Color 4 / 5 parsing and serialisation, an ICC profile reader, and a `~COLOR` sigil.

## Features

* **Color spaces** — more than 20 color space structs, including `Color.SRGB`, `Color.AdobeRGB`, `Color.RGB` (linear, in any of 24 named working spaces), `Color.Lab`, `Color.LCHab`, `Color.Luv`, `Color.LCHuv`, `Color.XYZ`, `Color.XyY`, `Color.Oklab`, `Color.Oklch`, `Color.HSLuv`, `Color.HPLuv`, `Color.HSL`, `Color.HSV`, `Color.CMYK`, `Color.YCbCr`, `Color.JzAzBz`, `Color.ICtCp`, `Color.IPT`, `Color.CAM16UCS`.

* **Top-level conversion API** — `Color.new/2` and `Color.convert/2,3,4` accept structs, hex strings, CSS named colors, atoms, or bare lists of numbers (with strict per-space validation) and convert between any pair of supported spaces. `Color.convert_many/2,3,4` is the batch equivalent. Alpha is preserved across every path.

* **Chromatic adaptation** — six methods (`:bradford`, `:xyz_scaling`, `:von_kries`, `:sharp`, `:cmccat2000`, `:cat02`). `Color.convert/3,4` auto-adapts the source illuminant when the target requires a fixed reference white.

* **ICC rendering intents** — wired into `Color.convert/3,4`: `:relative_colorimetric` (default), `:absolute_colorimetric`, `:perceptual`, `:saturation`. Optional black-point compensation via `bpc: true`.

* **ICC profile reader** — `Color.ICC.Profile` reads ICC v2 / v4 RGB→XYZ and gray profiles, with `curv` LUT and `para` parametric tone response curves, and CMYK profiles with `mft1` or `mft2` tables. Loads profiles like `sRGB IEC61966-2.1.icc`, `Display P3.icc`, `AdobeRGB1998.icc`, and most camera and scanner profiles.

* **Color difference (ΔE)** — CIE76, CIE94, CIEDE2000 (verified against the Sharma 2005 test data), and CMC l:c.

* **Contrast** — WCAG 2.x relative luminance and contrast ratio, APCA W3 0.1.9 (`L_c`), and `pick_contrasting/2` for accessibility helpers.

* **Mixing and gradients** — `Color.Mix.mix/4` interpolates in any supported space (default Oklab) with CSS Color 4 hue-interpolation modes (`:shorter`, `:longer`, `:increasing`, `:decreasing`). `Color.Mix.gradient/4` produces evenly spaced gradients.

* **Gamut checking and mapping** — `Color.Gamut.in_gamut?/2` and `Color.Gamut.to_gamut/3` with the CSS Color 4 Oklch binary-search algorithm or simple RGB clip.

* **Color harmonies** — Complementary, analogous, triadic, tetradic, and split-complementary in any cylindrical space (default Oklch).

* **Palette generation** — `Color.Palette.tonal/2` produces Tailwind / Radix style tonal scales in Oklch. `Color.Palette.theme/2` produces Material Design 3 style themes — five coordinated scales from one seed, with Material role tokens. `Color.Palette.contrast/2` produces Adobe Leonardo style contrast-targeted palettes that hit exact WCAG or APCA ratios against a chosen background. `Color.Palette.contrast_scale/2` produces contrast-constrained tonal scales (Ström-Awn style) where any two stops ≥ `apart` label units apart satisfy a minimum contrast ratio; its `:guarantee` field has the ratio that holds, which is lower when no scale can hold the one asked for.

* **Palette transforms** — `Color.Palette.sort/2` orders an arbitrary list of colours into a perceptually-sensible sequence (rainbow, stepped-hue grid, lightness ramp, or material-aware PBR order with `%Color.Material{}` finishes). `Color.Palette.summarize/3` reduces a list of N colours to at most K representatives by agglomerative clustering in Oklab, with mass weighting and centroid-aware swatch selection. `Color.Palette.Cluster` exposes the underlying `merge_until/3`, `merge_pair/2`, `representative/2`, and `distance/3` primitives so libraries that produce their own clusters can re-use the same algorithm.

* **K-means clustering** — `Color.Palette.KMeans.fit/3` groups weighted Oklab points (such as the bins of a colour histogram) into at most `k` clusters with k-means++ seeding and Hamerly-accelerated Lloyd iteration, returning each cluster's centroid and mass, heaviest first. It is deterministic for a given `:seed`, and is how [`:image`](https://hex.pm/packages/image) extracts palettes.

* **Color temperature** — CCT ↔ chromaticity, Planckian locus and CIE daylight locus.

* **CSS Color Module Level 4 / 5** — Full parser and serialiser for hex, named colors, `rgb()/rgba()`, `hsl()/hsla()`, `hwb()`, `lab()`, `lch()`, `oklab()`, `oklch()`, `color(srgb|display-p3|rec2020|…)`, `device-cmyk()`, `color-mix()`, relative color syntax, `none` keyword, and `calc()` expressions.

* **`~COLOR` sigil** — compile-time color literals in any supported space.

* **Spectral pipeline** — `Color.Spectral` and `Color.Spectral.Tables` provide the CIE 1931 2° and CIE 1964 10° standard observer CMFs, the D65 / D50 / A / E illuminant SPDs, emissive and reflective integration to XYZ, and a metamerism helper.

* **Blend modes** — All 16 CSS Compositing Level 1 modes (`:multiply`, `:screen`, `:overlay`, `:darken`, `:lighten`, `:color_dodge`, `:color_burn`, `:hard_light`, `:soft_light`, `:difference`, `:exclusion`, `:hue`, `:saturation`, `:color`, `:luminosity`, `:normal`).

* **Transfer functions** — sRGB, gamma 2.2 / 1.8, L*, BT.709, BT.2020, PQ (SMPTE ST 2084), HLG, Adobe RGB γ.

* **Pre-multiplied alpha helpers** — `Color.premultiply/1` and `Color.unpremultiply/1` for callers that need to round-trip pre-multiplied pixel data through the conversion pipeline.

* **Typed errors** — errors are exception structs that carry the offending value, the space, the reason, and any other relevant fields, returned as `{:error, exception}` by functions such as `Color.new/2` and `Color.CSS.parse/1`. See `Color.InvalidArgumentError`, `Color.InvalidColorError`, `Color.InvalidComponentError`, `Color.UnknownColorSpaceError`, `Color.UnknownColorNameError`, `Color.UnknownWorkingSpaceError`, `Color.UnknownIlluminantError`, `Color.InvalidHexError`, `Color.ParseError`, `Color.UnknownBlendModeError`, `Color.UnknownGamutMethodError`, `Color.UnknownSortKeyError`, `Color.MissingWorkingSpaceError`, `Color.UnsupportedTargetError`, `Color.ANSI.ParseError`, `Color.DesignTokensDecodeError`, `Color.ICC.ParseError` and `Color.PaletteError`, which most palette functions raise rather than return.

## Supported Elixir and OTP versions

`Color` requires **Elixir 1.17+** and **Erlang/OTP 26+**.

On OTP 26, also add the [json_polyfill](https://hex.pm/packages/json_polyfill) package, `{:json_polyfill, "~> 0.2 or ~> 1.0"}`: it provides the OTP 27 `:json` module that `Color` uses to encode JSON. OTP 27 and later need no extra dependency.

## Installation

Add `:color` to your dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:color, "~> 1.3"}
  ]
end
```

Then run `mix deps.get`.

## Quick start

The examples below tour the main areas of the API. Every function is documented, with examples, on [HexDocs](https://hexdocs.pm/color).

### Building colors

From a hex string, a CSS named color, a list of unit floats or 0..255 integers (assumed sRGB), or a list in any supported space:

```elixir
iex> Color.new("#ff0000")
{:ok, %Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: nil}}

iex> {:ok, purple} = Color.new("rebeccapurple")
iex> Color.to_hex!(purple)
"#663399"

iex> {:ok, rose} = Color.new(:misty_rose)
iex> Color.to_hex!(rose)
"#ffe4e1"

iex> Color.new([1.0, 0.5, 0.0])
{:ok, %Color.SRGB{r: 1.0, g: 0.5, b: 0.0, alpha: nil}}

iex> {:ok, orange} = Color.new([255, 128, 0])
iex> Color.to_hex!(orange)
"#ff8000"

iex> Color.new([0.7, 0.2, 30.0], :oklch)
{:ok, %Color.Oklch{l: 0.7, c: 0.2, h: 30.0, alpha: nil}}
```

### Converting

```elixir
iex> {:ok, lab} = Color.convert("#ff0000", Color.Lab)
iex> {Float.round(lab.l, 2), Float.round(lab.a, 2), Float.round(lab.b, 2)}
{53.24, 80.09, 67.2}

iex> {:ok, cmyk} = Color.convert(:rebecca_purple, Color.CMYK)
iex> {Float.round(cmyk.c, 3), Float.round(cmyk.m, 3), cmyk.y, cmyk.k}
{0.333, 0.667, 0.0, 0.4}

iex> {:ok, p3} = Color.convert("#ff0000", Color.RGB, :P3_D65)
iex> {Float.round(p3.r, 4), Float.round(p3.g, 4), Float.round(p3.b, 4)}
{0.8225, 0.0332, 0.0171}

iex> {:ok, labs} = Color.convert_many(["red", "green", "blue"], Color.Lab)
iex> Enum.map(labs, &Float.round(&1.l, 1))
[53.2, 46.2, 32.3]
```

A Display P3 green is outside sRGB. The `:perceptual` intent gamut-maps it with the CSS Color 4 Oklch algorithm instead of clipping it:

```elixir
iex> p3_green = %Color.RGB{r: 0.0, g: 1.0, b: 0.0, working_space: :P3_D65}
iex> {:ok, mapped} = Color.convert(p3_green, Color.SRGB, intent: :perceptual)
iex> Color.to_hex!(mapped)
"#00f942"
```

### Difference and contrast

```elixir
iex> Color.Distance.delta_e_2000("red", "rebeccapurple") |> Float.round(2)
46.18

iex> Color.Contrast.wcag_ratio("white", "#777") |> Float.round(2)
4.48

iex> Color.Contrast.wcag_level("black", "white")
:aaa

iex> Color.Contrast.apca("black", "white") |> Float.round(2)
106.04
```

### Mixing, gradients, harmonies

```elixir
iex> {:ok, middle} = Color.Mix.mix("red", "blue", 0.5, in: Color.Oklch)
iex> Color.to_hex!(middle)
"#ba00c2"

iex> {:ok, ramp} = Color.Mix.gradient("black", "white", 5)
iex> Enum.map(ramp, &Color.to_hex!/1)
["#000000", "#222222", "#636363", "#aeaeae", "#ffffff"]

iex> {:ok, pair} = Color.Harmony.complementary("red")
iex> length(pair)
2

iex> {:ok, triad} = Color.Harmony.triadic("red")
iex> length(triad)
3
```

### Palettes

See the [palette guide](https://hexdocs.pm/color/palettes.html) for background, research, and when to use each algorithm, the [visualizer guide](https://hexdocs.pm/color/visualizer.html) for the optional Plug-based web preview (`Color.Palette.Visualizer`), and the [integrations guide](https://hexdocs.pm/color/integrations.html) for building design-system tooling on top of `Color.Palette.Tonal.to_css/2` / `to_tailwind/2` / `to_tokens/2` and `Color.Gamut.SVG.render/1`.

A Tailwind / Radix style tonal scale places the seed, unchanged, at the stop nearest its lightness:

```elixir
iex> scale = Color.Palette.tonal("#3b82f6", name: "blue")
iex> scale.seed_stop
400
iex> Color.to_hex!(scale.stops[400])
"#3b82f6"
```

A Material Design 3 style theme builds five coordinated scales from one seed and resolves roles from them:

```elixir
iex> theme = Color.Palette.theme("#3b82f6")
iex> {:ok, primary} = Color.Palette.Theme.role(theme, :primary)
iex> {:ok, _on_primary} = Color.Palette.Theme.role(theme, :on_primary)
iex> {:ok, _surface_dark} = Color.Palette.Theme.role(theme, :surface, scheme: :dark)
iex> Color.to_hex!(primary)
"#5e9bff"
```

An Adobe Leonardo style palette finds a colour for each target contrast ratio against a background (here WCAG AA large, AA and AAA), and a Ström-Awn style scale keeps any two stops 500 or more apart at a contrast of at least 4.5:1:

```elixir
iex> accessible = Color.Palette.contrast("#3b82f6", background: "white", targets: [3.0, 4.5, 7.0])
iex> Enum.map(accessible.stops, &Float.round(&1.achieved, 1))
[3.0, 4.5, 7.0]

iex> guaranteed = Color.Palette.contrast_scale("#3b82f6", guarantee: {4.5, 500})
iex> guaranteed.guarantee
{4.5, 500}
```

Sort a bag of colours into a perceptual order, or reduce many colours to a few representatives by clustering in Oklab:

```elixir
iex> Color.Palette.sort(["#808080", "#0000ff", "#ff0000", "#00ff00"]) |> Enum.map(&Color.to_hex!/1)
["#808080", "#ff0000", "#00ff00", "#0000ff"]

iex> Color.Palette.summarize(["#ff0000", "#fe0202", "#0000ff", "#0202fe", "#00ff00"], 3)
...> |> Enum.map(&Color.to_hex!/1)
["#0000ff", "#ff0000", "#00ff00"]
```

### CSS Color 4 / 5

```elixir
iex> {:ok, color} = Color.CSS.parse("oklch(70% 0.15 180 / 50%)")
iex> Color.CSS.to_css(color)
"oklch(70% 0.15 180 / 0.5)"

iex> {:ok, mixed} = Color.CSS.parse("color-mix(in oklch, red 30%, blue)")
iex> Color.to_hex!(mixed)
"#8800ec"

iex> {:ok, relative} = Color.CSS.parse("rgb(from oklch(0.7 0.15 180) calc(r * 0.9) g b)")
iex> Color.to_hex!(relative)
"#00bca2"
```

### ~COLOR sigil

The sigil builds colours at compile time; a modifier selects the space:

```elixir
iex> import Color.Sigil
iex> ~COLOR[#ff0000]
%Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: nil}
iex> Color.to_hex!(~COLOR[rebeccapurple])
"#663399"
iex> Color.to_hex!(~COLOR[255, 128, 0]b)
"#ff8000"
iex> ~COLOR[0.63, 0.22, 0.13]o
%Color.Oklab{l: 0.63, a: 0.22, b: 0.13, alpha: nil}
```

### Spectral

```elixir
iex> {:ok, white} = Color.Spectral.to_xyz(Color.Spectral.illuminant(:D65))
iex> {Float.round(white.x, 4), white.y, Float.round(white.z, 4)}
{0.9504, 1.0, 1.0888}

iex> grey = %Color.Spectral{wavelengths: Color.Spectral.Tables.wavelengths(), values: List.duplicate(0.5, 81)}
iex> {:ok, xyz} = Color.Spectral.reflectance_to_xyz(grey, :D65)
iex> Float.round(xyz.y, 4)
0.5
iex> Color.Spectral.metamerism(grey, grey, :D65, :A)
{:ok, 0.0}
```

### ICC profiles

`Color.ICC.Profile` reads RGB, gray and CMYK profiles such as the Display P3 profile that ships with macOS:

```elixir
iex> {:ok, profile} = Color.ICC.Profile.load("/System/Library/ColorSync/Profiles/Display P3.icc")
iex> profile.description
"Display P3"
iex> {x, y, z} = Color.ICC.Profile.to_xyz(profile, {1.0, 0.0, 0.0})
iex> {Float.round(x, 4), Float.round(y, 4), Float.round(z, 4)}
{0.5151, 0.2412, -0.0011}
```

`Color.ICC.Profile.from_color/2` converts a color of any kind to the values of the profile's channels, for writing into an image that has that profile:

```elixir
iex> {:ok, values} = Color.ICC.Profile.from_color(profile, :red)
iex> Enum.map(values, &round(&1 * 255))
[234, 51, 35]
```

A gray profile has one channel, so `from_color/2` returns a list of one value for it. A CMYK profile has four, where `1.0` is full ink.

## Documentation

* [`guides/palettes.md`](https://hexdocs.pm/color/palettes.html) — how and why `Color.Palette` generates palettes the way it does, the research behind each algorithm, and which one to use for a given problem.

* [`guides/visualizer.md`](https://hexdocs.pm/color/visualizer.html) — the optional Plug-based palette visualizer, run standalone or mounted in a Phoenix or Plug application.

* [`guides/integrations.md`](https://hexdocs.pm/color/integrations.html) — building design-system tooling (token exports, CSS and Tailwind generation, gamut diagrams) on the public palette API.

The full module and function documentation is on [HexDocs](https://hexdocs.pm/color).

## Contributing

A `mix format` pre-commit hook is committed under `.githooks/`. Enable it once per clone with:

```bash
git config core.hooksPath .githooks
```

The hook formats every staged `.ex` / `.exs` file with `mix format` and re-stages the result, so commits never include unformatted code.

## License

Color is released under the Apache License 2.0; see [LICENSE.md](https://github.com/elixir-image/color/blob/v1.3.0/LICENSE.md).
