# Changelog

All notable changes to this project are documented here. The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/).

## [1.3.1] — December 27th, 2026

### Fixed

* Chromatic adaptation with `:cmccat2000` uses the published matrix, which had one wrong digit. Saturated colors came out wrong, by a CIE76 difference of about 16 for sRGB red adapted to D50; white and grays did not.

## [1.3.0] — December 14th, 2026

### Added

* `Color.InvalidArgumentError`, returned when an argument or option has a value a function cannot use.

* `Color.ICC.Profile.from_color/2` converts a color of any kind, such as `:red`, `"#ff0000"` or a `Color.Lab` struct, to the channel values of a profile, adapted to its white and clipped to its gamut.

* `Color.ICC.Profile` reads gray profiles, with an XYZ or a Lab connection space. Their colors are tuples and lists of one value, as in `to_xyz(profile, {0.5})`.

* `Color.ICC.Profile` reads CMYK profiles, and RGB and gray ones, that convert with `mft1` or `mft2` tables. `from_color/2` gives the inks for a color, `[c, m, y, k]` with `1.0` for full ink.

* `Color.ICC.Profile.srgb?/1` tells whether a profile is sRGB in effect: no 8-bit color moves by more than 1 in 255. The name of a profile does not say.

### Changed

* Conversions through XYZ, such as sRGB to Lab or Oklab, check every channel and take about 40–140% longer than in 1.2.0, mostly 0.15 to 0.4 µs each. Those between sRGB and HSL, HSV or CMYK take about 35–50% less.

### Fixed

* CSS `color(display-p3 …)`, `color(rec2020 …)` and `color(prophoto-rgb …)` decode their gamma-encoded channels, and `to_css/2` encodes them again; `color(display-p3 0.5 0.5 0.5)` is `#808080`, not `#bcbcbc`.

* CSS `lab()`, `lch()` and `xyz` are read, written, mixed and bound relative to the D50 or D65 white CSS defines, and `color(from <color> <space> …)` binds channels in that space.

* Every `from_xyz`, and each direct conversion such as `Color.HSL.from_srgb/1` or `Color.LCHab.to_lab/1`, returns an error instead of raising for a struct with a missing, non-numeric or out-of-range channel or alpha.

* An improper list of options, such as `[{:by, :hue} | 1]`, is an error rather than a raise, as are a non-string name given to `Color.SRGB.from_name/1` and a function that is not a stream given to `Color.convert_many/2`.

* `Color.CSS.to_css/2` raises the error `Color.to_css/2` returns for an invalid struct; it wrote `rgb(255 255 255)` for an empty `%Color.SRGB{}`.

* Colors outside the gamut of `Color.SRGB`, `Color.Rec2020`, `Color.HSL`, `Color.HSV` and `Color.YCbCr` convert to and from the negative channels CSS defines: `color(display-p3 0 1 0)` has an sRGB red of -0.51, not -2.91.

* `Color.ICtCp.from_xyz/2` with `transfer: :hlg` no longer raises for a color with a negative LMS response, such as `%Color.XYZ{x: 0.0, y: 0.0, z: 1.0}`.

* A CSS `hsl()` saturation below 0% is clamped to 0%, as CSS Color 4 specifies, so `hsl(30 -50% 50%)` is `#808080`. A relative `hsl(from …)` is not clamped.

* `to_css/2` writes a negative saturation or chroma as the positive one at the opposite hue, so a color lighter than white, such as `oklch(1 0.05 30)`, reads back from `hsl()` as itself and not as white.

* `Color.HSL.to_srgb/1`, `Color.HSV.to_srgb/1` and CSS `hwb()` take a hue any number of turns outside `[0, 1]`, so `hwb(750 0% 0%)` is `#ff8000` and not `#000000`.

* A CSS relative color with no alpha takes the alpha of its source color, so `rgb(from rgb(255 0 0 / 0.5) r g b)` is `#ff000080` and not `#ff0000`.

* `Color.Palette.contrast_scale/2` keeps its guarantee between every two stops, for any seed, background and metric, by moving the stops around the seed; before, most seeds had a pair below it, as low as 3.8:1 for 4.5:1.

* `Color.Palette.contrast/2` never puts a stop short of its target, where about 4% of stops missed by 0.1% to 4%: each is on the target or just past it, in hex too.

* `Color.Palette.contrast/2` puts every stop on the side of the background, lighter or darker, that has more contrast, where the stops for a mid-tone background were a mix of both.

* When no scale can hold the `:guarantee` asked for, the `:guarantee` field of a `Color.Palette.ContrastScale` has the lower ratio that its stops do hold, and a stop out of reach is black or white, not a mid-tone.

* A hex string with a character that is not a hex digit, such as `"#ff00é0"` or `"#+1+2+3"`, is a `Color.InvalidHexError`; the first raised a `MatchError`, and the second was read as `#010203`.

* CSS `color-mix()` takes a percentage before or after its color, as in `40% red`, and rejects one outside 0% to 100%, an unknown hue method such as `in hsl junk`, and a hue method for a space that has no hue.

* CSS `color-mix()` percentages that sum to more than 100% are scaled down without raising the alpha above 1, so `color-mix(in srgb, red 80%, blue 60%)` is an opaque `#92006d`.

* CSS `color-mix()` interpolates `srgb-linear` in linear light and `hwb` in HWB, and accepts the `display-p3`, `a98-rgb`, `prophoto-rgb` and `rec2020` spaces.

* The palette functions raise `Color.PaletteError` for options that are not a keyword list, an unknown `:scheme`, malformed `:weights`, or an unknown gamut in `gamut_report/2` and `in_gamut?/2`, which reported every stop out of gamut.

* Every `from_xyz` function, `Color.XYZ.adapt/3`, the CSS, ANSI and hex parsers, `Color.ICC.Profile.load/1`, `Gamut.Diagram.chromaticity/2`, `KMeans.fit/3` and `Contrast.pick_contrasting/2` return an error for a value of the wrong type instead of raising.

* `Color.ICC.Profile` applies the parametric curves of types 1, 2 and 4, which it treated as linear. Some Display P3 photos have a profile of type 4.

* `Color.ICC.Profile.from_xyz/2` gives the edge of the flat part of a table curve that starts or ends flat, as that of an e-sRGB profile does, and not `0.0` or `1.0`.

* `Color.ICC.Profile.parse/1` returns an error for a profile that is cut short or damaged, instead of raising, and `to_xyz/2` and `from_xyz/2` do not raise for any profile it accepts.

* `Color.ICC.Profile.parse/1` returns an error for a profile littleCMS refuses: a version after 4.4, an unknown device class, or a repeated tag. Tags past the size in the header are ignored.

* The `:version` of a `Color.ICC.Profile` is right: `"2.1"` and `"4.3"`, where it was `"2.16"` and `"4.48"`.

* `Color.Material.to_pbr_tuple/2` raises `Color.PaletteError` for an unknown option or a `:metallic_threshold` outside `(0.0, 1.0]`, which it put in bucket 0.

* `Color.convert_many/3,4` returns `Color.InvalidArgumentError` for an improper list, and `Color.Palette.sort/2`, `summarize/3` and `Cluster.from_colors/2` raise `Color.PaletteError`, rather than `FunctionClauseError` or `ArgumentError`.

* `Color.sort/2` returns `Color.InvalidArgumentError` for an unknown option key, options that are not a keyword list, or an improper list of colors, rather than ignoring or raising.

* The CSS parser clamps a negative `lch()` or `oklch()` chroma to 0 and the lightness of `lab()`, `lch()`, `oklab()` and `oklch()` to its range, so `oklch(0.5 -0.1 30)` is `#636363`, as in Chrome.

* The CSS parser rejects what CSS Color 4 and browsers reject: mixed separators as in `rgb(1,2 3)`, commas outside `rgb()`, `hsl()` and `device-cmyk()`, and an alpha without its `/` as in `rgba(255 0 0 0.5)`.

* The CSS parser also rejects, with commas, what CSS allows only with spaces: numbers mixed with percentages as in `rgb(50%, 128, 0)`, `none` as in `rgb(none, 0, 0)`, and percentages as in `device-cmyk(0%, 100%, 100%, 0%)`.

* The CSS parser reads a carriage return or a form feed as whitespace, so a color split over lines that end in CRLF parses.

* The CSS parser accepts unitless `hsl(30 50 50)` and `hwb(30 10 20)`, and the `calc()` constants `infinity`, `-infinity`, `NaN`, `e` and `pi`; `calc()` division by zero is infinite rather than an error.

* A percentage in `calc()` stays a percentage, so `rgb(calc(50%) 0 0)` is `#800000`, not `#320000`, and adding it to a number, as in `calc(l + 10%)`, is an error as in CSS.

* The CSS parser accepts percentages for the `lab()` and `oklab()` a and b, the `lch()` and `oklch()` chroma and the `color()` channels, and rejects an angle anywhere but a hue, as in `rgb(1deg 2 3)`.

* The CSS parser reads `.5`, `30DEG` and numbers too large for a float, and `calc()` reads `1e3`, angles and a nested `calc()`.

* `Color.CSS`, `Color.ANSI.parse/1`, `Color.DesignTokens.decode/1` and the palette visualizer no longer raise for a number with more digits than can be converted, such as an exponent of a million digits.

* The CSS parser returns an error instead of raising for a string that is not valid UTF-8, for an angle or `none` after `from`, and for an angle too large for a float.

* The CSS parser clamps an alpha outside `[0, 1]` at parse time, as CSS Color 4 and browsers do, so `rgb(255 0 0 / 2)` is opaque red again rather than an error from `Color.to_hex/1`.

* Conversions return `Color.InvalidColorError` instead of raising `ArithmeticError` for a channel or XYZ beyond ±1e15, an out-of-range PQ or HLG signal, or a CAM16, Luv, xyY or HSV value with no finite result.

* `Color.HSL.from_srgb/1` returns a saturation of 0 at lightness 0 or 1, as CSS Color 4 does, instead of dividing by zero for an out-of-gamut sRGB such as `rgb(150% 50% 50%)`.

* `Color.LED.RGBW.from_srgb/2` and `Color.LED.RGBWW.from_srgb/2` raise `ArgumentError` for a white temperature outside `[1667, 25000]` K, so they never build a pixel `to_xyz/1` rejects.

* `Color.LED.RGBW` and `Color.LED.RGBWW` `to_srgb/1` and `to_xyz/1` return an error for a non-struct, a channel that is not a number, an invalid alpha or a white temperature outside `[1667, 25000]` K, instead of raising.

* Each color-space module's `to_xyz` returns an error for a struct with a channel that is not a number, an invalid alpha or an unknown variant, transfer or illuminant, instead of raising or passing it through.

* `Color.to_xyz/1` checks the struct as `Color.convert/2` does, returning an error for a missing or non-numeric channel, a bad alpha or an unknown parameter instead of raising `ArithmeticError`.

* CSS `color(rec2020 …)` and DTCG `"rec2020"` tokens use the 2.4 gamma of the current CSS Color 4 editor's draft, so `color(rec2020 0.5 0.5 0.5)` is `#787878`, not `#8b8b8b`. `Color.Rec2020` keeps the BT.2020 curve and is re-encoded when written as CSS or a token.

* `Color.Palette.theme/2` and `Color.Palette.Theme.new/2` raise `Color.PaletteError` for a chroma option that is not a non-negative number or a hue rotation that is not a number, and `:hue_drift` must be a boolean in every palette.

* The palette functions raise `Color.PaletteError` for an invalid seed, background, color, `:gamut`, token `:space` or `semantic/3` category or option, instead of `MatchError`, `ArgumentError` or `FunctionClauseError`. `to_tokens/2` `:space` no longer claims to accept `Color.RGB`, which never worked.

* `Color.Temperature.cct/1` returns an error for black, which has no chromaticity, instead of reporting about 6500 K, and for the chromaticity `y = 0.1858` instead of raising.

* `Color.Gamut.to_gamut/3`, `Color.XYZ.adapt/3`, `Color.Lab.to_xyz/2`, `Color.Luv.to_xyz/2`, `Color.JzAzBz` and `Color.ICtCp` conversions return an error for an unknown option key, a `:reference_luminance` that is not positive or an unknown `:transfer`.

* `Color.CAM16UCS.from_xyz/2` and `to_xyz/2` accept the named surrounds `:average`, `:dim` and `:dark`, and return an error for an unknown option or a viewing condition that is not a positive number, instead of raising.

* `Color.Spectral.to_xyz/2`, `reflectance_to_xyz/3` and `metamerism/4` return errors for a zero spectrum, mismatched, non-numeric or unordered wavelengths and values, an unknown illuminant or observer, and unknown options, instead of raising or integrating a truncated spectrum.

* `Color.Contrast.pick_contrasting/2` returns an error for an invalid candidate or a `candidates` argument that is not a non-empty list, instead of raising `MatchError` or `Enum.EmptyError`.

* `Color.to_ansi/2` and `Color.to_css/2` return `Color.InvalidArgumentError` for an unknown option, `:mode`, `:layer` or `:as`; `Color.ANSI.to_string/2` and `Color.CSS.to_css/2` raise it in place of `ArgumentError`, `FunctionClauseError` or `Color.ParseError`.

* `Color.to_css/2` and `Color.CSS.to_css/2` honour every documented `:as` form (`:hsl`, `:lab`, `:lch`, `:oklab`, `:oklch` as well as `:rgb`, `:hex` and `:color`) for any color, not only `Color.SRGB`.

* The CSS named color `transparent` is transparent black, `rgb(0 0 0 / 0)`, so `Color.to_hex("transparent")` is `"#00000000"`, not `"#000000"`.

* The Oklab matrices are derived from the library's sRGB matrix and the CSS Color 4 64-bit `M2`, so white and grays have an Oklch chroma of about 1e-10 instead of 8.7e-5. Oklab values move by up to 1e-4, and some tonal and theme palette stops by a level or two per channel, at most 4.

* `Color.Palette.summarize/3` breaks an exact tie between two achromatic members by mass and then input order, not by floating-point noise.

* CSS `color-mix()`, `Color.Mix.mix/4` and `Color.Mix.gradient/4` premultiply alpha and give an achromatic color the other color's hue, as CSS Color 4 specifies, so white mixed with blue stays blue.

* `Color.Mix.mix/4` and `Color.Mix.gradient/4` bring both colors to D65 before interpolating in Lab, LCH, Luv or XYZ, instead of mixing values relative to different whites.

* `Color.DesignTokens` reads and writes the DTCG ranges and spaces: `hsl` hue in degrees and percentages as 0..100, `lab` and `lch` at D50, gamma-encoded `display-p3`, `rec2020` and `prophoto-rgb`, `hwb` and `"none"`.

* `Color.DesignTokens` decodes `display-p3` to the `:P3_D65` working space, encodes a `Color.RGB` in any known working space, rejects non-numeric components, and writes a six-digit `"hex"`.

* Hex, `rgb()` and ANSI output round a channel at exactly half a level up, absorbing floating-point error from a conversion through XYZ.

* `Color.convert/2,3,4` and `Color.convert_many/2,3,4` return a color already in the target space unchanged, instead of converting it through XYZ, which added floating-point error and renormalised CMYK, gray hues and YCbCr or ICtCp variants.

* `Color.convert/3,4` and `Color.convert_many/3,4` to `Color.RGB` with the `:perceptual` or `:saturation` intent return linear `%Color.RGB{}` in the working space; for `:SRGB`, `:Adobe`, `:Apple` and `:Rec2020` they returned the gamma-encoded struct.

* `Color.Gamut.to_gamut/3`, and so the `:perceptual` and `:saturation` intents, leave a color already inside the gamut unchanged; it was moved by about 5e-8 through a round trip in Oklch.

* Working-space matrices and chromatic-adaptation cone responses are computed at compile time; conversions no longer write lazy caches to `:persistent_term`, and `Color.RGB.to_xyz/1` and `from_xyz/2` return an error for an unknown working space instead of raising.

* `Color.Mix.mix/4`, `Color.Mix.gradient/4`, the `Color.Harmony` functions and `Color.sort/2` return an error instead of raising for an unsupported `:in` space, an unknown `:hue`, `:by` or `:order`, or a bad `t`, `steps`, rotation or input list.

* `Color.to_xyz/1` returns `{:error, %Color.InvalidColorError{}}` for a value that is not a color struct, instead of raising `FunctionClauseError`.

* The `Color.CAM16UCS` docs name the `:xyz_w`, `:la`, `:yb` and `:surround` options the conversions read, in place of a `:viewing_conditions` map they never read.

* Every public function's doc has Arguments, Options, Returns and Example sections; `Color.ICC.Profile` and the visualizer are now doctested.

* Every public function has a `@spec`, including the `to_xyz` and `from_xyz` functions of every color space and the conversion math in `Color.Conversion.Lindbloom` and `Color.Conversion.Oklab`, so Dialyzer checks callers against them.

* Conversions between `Color.SRGB`, `Color.HSL`, `Color.HSV` and `Color.CMYK` go through sRGB alone rather than XYZ, so `Color.to_hex("hsl(0 0% 50%)")` is `"#808080"` as in a browser, not `"#807f80"`.

* `Color.new/1`, and so every conversion, checks a color struct: a non-numeric channel, a bad alpha or an unknown illuminant, working space, variant or transfer is an error, even for a same-space conversion, and an out-of-range hue is wrapped.

* `Color.Mix.mix/4` returns an error for a `t` outside `[0, 1]`, and `Color.Mix` and `Color.Harmony` functions return an error for an unknown option key or an option list that is not a keyword list.

* The `Color.convert_many/3` spec accepts a working space as its third argument, so Dialyzer no longer rejects the documented `convert_many(colors, Color.RGB, :SRGB)` form.

* `Color.convert/2,3,4` and `convert_many/2,3,4` check every option before converting and return `Color.InvalidArgumentError` for an unknown key or `:intent`, `:adaptation` or `:bpc` value, instead of raising or ignoring it.

* `Color.XYZ.adapt/3`, and so `Color.convert/2,3,4` and `convert_many/2,3,4`, return `Color.UnknownIlluminantError` or `Color.InvalidArgumentError` instead of raising for an unknown illuminant, observer angle or `:adaptation` method, as do `Color.Lab`, `Color.Luv` and `Color.XyY` conversions.

## [1.2.0] — December 9th, 2026

### Added

* `Color.Palette.Sort.strategies/0` returns the strategies `Color.Palette.Sort.sort/2` accepts, so a caller can check a strategy before sorting instead of rescuing `Color.PaletteError`.

### Fixed

* Using Color as a path or git dependency on OTP 26 no longer fails with "Unknown dependency json_polyfill". Applications on OTP 26 add `{:json_polyfill, "~> 0.2 or ~> 1.0"}` themselves, as the README describes.

## [1.1.0] — December 8th, 2026

### Added

* `Color.Palette.KMeans.fit/3` — weighted k-means clustering of Oklab points with k-means++ seeding, for clustering colour histograms. Seeded deterministically by an integer `:seed`, with the same chromatic-axis weighting as `Color.Palette.Cluster`.

## [1.0.0] — November 18th, 2026

First stable release. The public API is now covered by semantic versioning: the surface documented in the moduledocs and guides will not break within the 1.x line.

### Breaking changes

* `Color.to_hex/1`, `Color.to_css/1,2`, and `Color.to_ansi/1,2` now return `{:ok, string}` or `{:error, exception}` and no longer raise on invalid input, bringing them in line with the rest of the library. The raising variants are available as `Color.to_hex!/1`, `Color.to_css!/1,2`, and `Color.to_ansi!/1,2`.

### Changed

* The CI matrix pins every row to an exact Elixir and OTP patch release, and the lint row now also runs `mix credo --strict` and `MIX_ENV=release mix docs --warnings-as-errors`.

### Added

* `.credo.exs` with the project's strict configuration, added as a `:dev` / `:test` dependency.

## [0.13.0] — May 2nd, 2026

### Added

* `Color.Palette.summarize/3` — reduce an arbitrary list of colours to *k* representative colours by agglomerative bottom-up clustering in Oklab. Chromatic axes are weighted 2× over lightness in the distance metric (perceptual: hue mismatch dominates lightness mismatch); each cluster's representative is chosen with a centroid-aware rule (highest mass-weighted chroma for chromatic centroids, closest-to-centroid for achromatic). Available as `Color.Palette.summarize/3` (façade) or directly as `Color.Palette.Summarize.summarize/3`.

* `Color.Palette.Cluster` — public low-level clustering primitives (`from_colors/2`, `merge_until/3`, `merge_pair/2`, `representative/2`, `distance/3`). Exposed as a stable seam so libraries that produce their own clusters (notably K-means over image pixels in `:image`) can re-use the same Oklab metric and centroid-aware rep selection without algorithmic drift. `Color.Palette.Summarize` is now a thin wrapper over `Cluster`.

* `/spectrum` route in `Color.Palette.Visualizer` — diagnostic view that renders an arbitrary colour list as a hue-frequency strip in Oklch, with achromatic entries shown separately by lightness. Useful for spotting hue gaps and chromatic/achromatic balance in any palette.

### Changed

* `Color.Palette.sort/2`'s default `:hue_origin` is now `15.0°` (was `0.0°`), placing the hue-circle cut just below pure red so the deepest reds anchor at the start of the strip and magentas/pinks (Oklch H < 15°) wrap past purple to the end. Pass `hue_origin: 0.0` to restore the previous cut-at-zero behaviour. The default applies to both `:hue_lightness` and `:stepped_hue` strategies.

## [0.12.1] — April 25th, 2026

### Fixed

* Conditionally compile Visualizer and Standalone on optional deps.

## [0.12.0] — April 23rd, 2026

### Added

* `Color.Palette.sort/2` to sort colors.

* Add Color.Material and :material_pbr sort strategy for mixed finishes.

### Fixed

* Pin form row under header and add favicon link.

## [0.11.0] — April 20th, 2026

### Added

* Add :chroma_ceiling option and expose :gamut in tonal visualizer.

* Drop seed label on gamut plot and add white-point legend entry.

* Propagate palette gamut and ceiling between tonal and gamut tabs

## [0.10.0] — April 19th, 2026

### Added

* Add `Color.Rec2020` and `Color.AppleRGB` spaces and extend `Color.Spectral` with B, C, F2, F7, F11 illuminants and blackbody/1.

## [0.9.0] — April 16th, 2026

### Fixed

* Add the seed as a URL param so the seed travels to each tab in the visualizer.

## [0.8.0] — April 16th, 2026

### Fixed

* Smooth the tonal lightness gradient for the palette.

### Changed

* Generate Tailwind 4 classes, not Tailwind 3.

## [0.7.0] — April 16th, 2026

### Changed

* Generate Tailwind 4 classes, not Tailwind 3.

## [0.6.0] — April 15th, 2026

### Added

* `Color.Palette.semantic/3` and `semantic_categories/0` — synthesise a colour in a chosen category (semantic `:success`, `:danger`, `:warning`, `:info`, `:neutral`, or raw hue `:red`, `:orange`, `:yellow`, `:green`, `:teal`, `:blue`, `:purple`, `:pink`) from a seed while preserving the seed's Oklch lightness and chroma. Lets a brand colour drive a matched set of semantic accents — a success green that feels like the same palette as the brand blue — without hand-picking every one. Options: `:chroma_factor` to mute, `:lightness` to override, `:gamut` to target a non-sRGB display. Canonical workflow is `semantic/3` → any palette generator (`tonal/2`, `theme/2`, `contrast/2`, `contrast_scale/2`) to produce a full scale for the role.

* Palette gamut checks. `Color.Palette.in_gamut?/2` and `Color.Palette.gamut_report/2` answer "is every stop in this palette inside the chosen RGB working space?", with `gamut_report/2` returning a per-stop breakdown listing exactly which stops failed.

* Public APIs for designer-tool integrations.
  * `Color.Palette.Tonal.to_css/2` and `Color.Palette.ContrastScale.to_css/2` emit CSS custom-property blocks (selector and name prefix configurable).
  * `Color.Palette.Tonal.to_tailwind/2` and `Color.Palette.ContrastScale.to_tailwind/2` emit `theme.extend.colors` fragments ready for `tailwind.config.js`.
  * `Color.Gamut.SVG.render/1` renders a complete chromaticity-diagram SVG — projection, gamut overlays, Planckian locus, seed / palette overlays, sizing, and colour overrides all under a single keyword-list API.

* `Color.Gamut.Diagram` — pure-data module for chromaticity diagrams.

* `Color.Palette.Visualizer` gains a `/gamut` tab rendering an inline SVG chromaticity diagram.

* `Color.Palette.ContrastScale` — a fourth palette algorithm, inspired by Matt Ström-Awn's [Generating colour palettes with math](https://mattstromawn.com/writing/generating-color-palettes/).

* `Color.DesignTokens` — encode and decode W3C [Design Tokens Community Group](https://www.designtokens.org/tr/2025.10/color/) color tokens (2025.10 draft).

* `Color.Palette.Tonal.to_tokens/2`, `Color.Palette.Theme.to_tokens/2`, and `Color.Palette.Contrast.to_tokens/2` emit each palette type as a DTCG-compliant token map ready for `:json.encode/1`.

* `Color.Palette.Visualizer` Tonal and Theme views now include a "Design Tokens (W3C DTCG)" export block alongside the existing CSS custom properties and Tailwind config blocks, showing the palette as pretty-printed JSON ready to copy into a `tokens.json` file.

* `Color.Palette.Visualizer` seed input is now a native `<input type="color">` paired with a text input. Clicking the picker opens the OS colour picker; typing a named colour, `oklch(...)`, or any other CSS syntax still works via the text field. On submit the server prefers the text field if it was changed, otherwise uses the picker's value. The picker is pre-initialised to the resolved hex of whatever the current seed is, so `seed=rebeccapurple` opens the picker on `#663399`.

## [0.5.0] — April 14th, 2026

### Added

* `Color.Palette` module with three palette-generation algorithms for design systems and web sites.

* `Color.Palette.Visualizer` — a Plug-based web UI for previewing the three palette algorithms. Three views modelled on [UI Colors](https://uicolors.app/generate) (Tonal), [Material Theme Builder](https://material-foundation.github.io/material-theme-builder/) (Theme), and [Adobe Leonardo](https://leonardocolor.io/) (Contrast).

## [0.4.0] — April 12th, 2026

### Added

* `Color.LED` module with support for multi-channel addressable LED pixels that include extra white channels. `Color.LED.RGBW` covers four-channel pixels (R, G, B, W) used by WS2814 and SK6812-RGBW. `Color.LED.RGBWW` covers five-channel RGB+CCT pixels (R, G, B, WW, CW) used by WS2805 and several SK6812 variants. Both provide `from_srgb/2`, `to_srgb/1`, and `to_xyz/1`. `Color.LED.chip_options/1` returns recommended extraction options for common chip variants (`:ws2814_ww`, `:ws2814_nw`, `:ws2814_cw`, `:sk6812_ww`, `:sk6812_nw`, `:sk6812_cw`, `:ws2805`).

* `Color.ANSI` module for parsing and emitting ANSI SGR colour escape sequences. Supports 16-colour, 256-colour indexed, and 24-bit truecolor forms, with perceptual nearest-palette matching (CIEDE2000) when encoding to the 16- or 256-colour palette. Includes `parse/1`, `to_string/2`, `wrap/3`, `nearest_256/1`, `nearest_16/1`, `palette_256/0`, `palette_16/0`, and a typed `Color.ANSI.ParseError` exception.

* Top-level `Color.to_hex/1`, `Color.to_css/1,2`, and `Color.to_ansi/1,2` convenience functions that accept any input `Color.new/1` accepts and raise a typed exception on failure.

### Changed

* Changed the module `Color.CSSNames` to `Color.CSS.Names`

* Changed all colorspace module names to be the closest possible match to their standard names.

## [0.3.0] — April 10th, 2026

### Added

* Twenty-one color-space struct modules covering CIE, modern perceptual, HDR, video, device, and web spaces: `Color.SRGB`, `Color.AdobeRGB`, `Color.RGB` (linear, in any of 24 named working spaces), `Color.Lab`, `Color.LCHab`, `Color.Luv`, `Color.LCHuv`, `Color.XYZ`, `Color.XyY`, `Color.Oklab`, `Color.Oklch`, `Color.HSLuv`, `Color.HPLuv`, `Color.HSL`, `Color.HSV`, `Color.CMYK`, `Color.YCbCr`, `Color.JzAzBz`, `Color.ICtCp`, `Color.IPT`, `Color.CAM16UCS`.

* Top-level `Color.new/1,2`, `Color.convert/2,3,4`, `Color.convert_many/2,3,4`, `Color.luminance/1`, `Color.sort/2`, `Color.premultiply/1`, `Color.unpremultiply/1`.

* Chromatic adaptation (`Color.XYZ.adapt/3`) with six methods: `:bradford`, `:xyz_scaling`, `:von_kries`, `:sharp`, `:cmccat2000`, `:cat02`. `Color.XYZ.apply_bpc/3` for black point compensation.

* ICC rendering intents wired into `Color.convert/3,4`: `:relative_colorimetric` (default), `:absolute_colorimetric`, `:perceptual`, `:saturation`. Optional `bpc: true` and `adaptation:` method override.

* `Color.ICC.Profile` matrix-profile reader covering ICC v2/v4 RGB→XYZ profiles with `curv` LUT and `para` parametric (types 0–4) tone response curves; `load/1`, `parse/1`, `to_xyz/2`, `from_xyz/2`.

* Color difference metrics (`Color.Distance`): CIE76, CIE94, CIEDE2000 (verified against Sharma 2005), and CMC l:c.

* Contrast (`Color.Contrast`): WCAG 2.x relative luminance and contrast ratio, APCA W3 0.1.9, contrast-aware `pick_contrasting/2`.

* Color mixing and gradients (`Color.Mix`) with the default Oklab interpolation space and CSS Color 4 hue-interpolation modes.

* Gamut checking and mapping (`Color.Gamut`) with both `:clip` and the CSS Color 4 Oklch binary-search perceptual algorithm.

* Color harmonies (`Color.Harmony`) — complementary, analogous, triadic, tetradic, split-complementary — in any cylindrical space.

* Color temperature (`Color.Temperature`): McCamy CCT, Planckian and CIE daylight loci, `xyz/2`.

* CSS Color Module Level 4 / 5 parser and serialiser (`Color.CSS`): hex, named colors, all standard color functions, `color()` with display-p3 / a98-rgb / prophoto-rgb / rec2020 / xyz, `device-cmyk()`, `color-mix()`, relative color syntax, `none`, and `calc()` expressions.

* CSS named colors (`Color.CSSNames`): all 148 CSS Color Module Level 4 names plus `chromagreen` and `chromablue`. Atom and snake-case input. Reverse `nearest/1` lookup via CIEDE2000.

* `~COLOR` sigil (`Color.Sigil`) for compile-time color literals, compile-fenced behind Elixir 1.15.

* Spectral pipeline (`Color.Spectral` + `Color.Spectral.Tables`): CIE 1931 2° and CIE 1964 10° standard observer CMFs, D65 / D50 / A / E illuminant SPDs, emissive and reflective integration, metamerism index.

* All sixteen CSS Compositing Level 1 blend modes (`Color.Blend`).

* Transfer functions (`Color.Conversion.Lindbloom`): sRGB, gamma 2.2 / 1.8, L*, BT.709, BT.2020, PQ (SMPTE ST 2084), HLG, Adobe RGB γ.

* Typed exception modules under `Color.*Error` for every fallible function. Every error returns `{:ok, _}` or `{:error, %SomeError{...}}` with semantic fields.

* Public `Color.Behaviour` declaring the `to_xyz/1` and `from_xyz/1` contract that every color-space struct module satisfies.

* `Color.is_color/1` and `Color.is_css_name/1` compile-time guards plus `Color.color?/1`, `Color.css_name?/1`, and `Color.validate_transparency/1` migration helpers.

* `@type t` on every public color-space struct module and `@spec` annotations across the public API.

* Benchee benchmark suite under `bench/` covering single-color conversions, batch vs `Enum.map`, and the `:persistent_term` working-space cache.

* Property-based test suite (`test/property_test.exs`) covering round-trip identity, alpha preservation, hue wrap-around, gamut-mapping invariance, ΔE symmetry, mix endpoint identity, and WCAG contrast bounds across every supported space.

### Performance

* `Color.RGB.WorkingSpace.rgb_conversion_matrix/1` results are cached in `:persistent_term` so repeated lookups for the same named space are constant-time after the first call.

