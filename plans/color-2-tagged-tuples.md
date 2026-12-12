# Tagged tuples for color 2.0

**Status:** planning, 2026-12-12

Color 1.x has public functions that return a bare value and raise, or return a wrong value, when given bad input. Returning `{:ok, value} | {:error, exception}` instead changes their specs, so they move together in color 2.0 (decided by Kip, 2026-12-11), alongside the palette API. Until then each keeps its 1.x behaviour, and fixes in 1.x are limited to raising a typed exception in place of a `MatchError`, `KeyError` or `FunctionClauseError` where that does not change a spec.

Every row below was confirmed by calling the function with the bad input on 2026-12-12 (color at `0f5d01c`). The numeric primitives in `Color.Conversion.Lindbloom`, `Color.Conversion.Oklab` and `Color.Spectral.Tables`, which take numbers and tables rather than caller input, are out of scope.

## Raise on bad input

| Function | Bad input | Raises |
|---|---|---|
| `Color.luminance/1`, `Color.relative_luminance/1` | an unknown color | `MatchError` |
| `Color.premultiply/1`, `Color.unpremultiply/1` | a value that is not a color | `FunctionClauseError` |
| `Color.Contrast.relative_luminance/1`, `wcag_ratio/2`, `wcag_level/2`, `apca/2` | an unknown color | `MatchError` |
| `Color.Distance.delta_e_76/2`, `delta_e_94/3`, `delta_e_2000/3`, `delta_e_cmc/3` | an unknown color | `MatchError` |
| `Color.Distance.delta_e_94/3` | an unknown `:application` | `CaseClauseError` |
| `Color.ANSI.to_string/2`, `wrap/3` | an unknown color or option | the color's error, `Color.InvalidArgumentError` |
| `Color.ANSI.nearest_256/1`, `nearest_16/1` | an unknown color | `Color.UnknownColorNameError` |
| `Color.CSS.to_css/2` | an invalid color, or an unknown option or `:as` | the error `Color.to_css/2` returns |
| `Color.SRGB.scale255/1`, `unscale255/2` | a channel that is not a number, or an integer too large for a float | `ArithmeticError` |
| `Color.DesignTokens.encode/2`, `encode_token/2` | an unparseable color, an unsupported struct such as `Color.YCbCr` | `ArgumentError` |
| `Color.DesignTokens.encode/2`, `encode_token/2` | an unknown `:space` | `MatchError` |
| `Color.DesignTokens.encode/2`, `encode_token/2` | an unknown working space or illuminant on the struct | `Color.UnknownWorkingSpaceError`, `Color.UnknownIlluminantError` |
| `Color.Spectral.illuminant/1` | an unknown illuminant | `FunctionClauseError` |
| `Color.Spectral.blackbody/1` | a temperature that is not positive | `FunctionClauseError` |
| `Color.Spectral.cmf/1` | an observer other than 2 or 10 | `FunctionClauseError` |
| `Color.Temperature.xy/1`, `planckian/1`, `xyz/2` | a temperature of 0 | `ArithmeticError` |
| `Color.Gamut.Diagram.spectral_locus/2` | an unknown projection or `:observer` | `FunctionClauseError` |
| `Color.Gamut.Diagram.triangle/2` | an unknown working space | `KeyError` |
| `Color.Gamut.Diagram.planckian_locus/2` | a range that includes 0 | `ArithmeticError` |
| `Color.Gamut.Diagram.uv_to_xy/1`, `xy_to_uv/1` | a value that is not an `{x, y}` tuple | `FunctionClauseError` |
| `Color.Gamut.SVG.render/1` | an unknown `:projection` | `FunctionClauseError` |
| `Color.Palette.tonal/2`, `theme/2`, `contrast/2`, `contrast_scale/2` and the `new` functions of their modules | an invalid seed, `:background`, `:gamut` or option | `Color.PaletteError` |
| `Color.Palette.semantic/3` | an invalid seed, category, `:gamut`, `:lightness` or `:chroma_factor` | `Color.PaletteError` |
| `Color.Palette.sort/2`, `summarize/3`, `Color.Palette.Sort.sort/2`, `Color.Palette.Cluster.from_colors/2` | an invalid color, list, `k`, option, sort key or weight | `Color.PaletteError` |
| `to_tokens/2` of `Color.Palette.Tonal`, `Theme`, `Contrast` and `ContrastScale` | a `:space` tokens cannot be written in | `Color.PaletteError` |
| `Color.Palette.gamut_report/2`, and `to_tokens/2`, `to_css/2` and `to_tailwind/2` of the palette modules | a value that is not a palette | `FunctionClauseError` |
| `Color.Material.new/2`, `to_pbr_tuple/2` | an invalid color or option | `Color.PaletteError` |
| `Color.LED.RGBW.from_srgb/2`, `Color.LED.RGBWW.from_srgb/2` | an unknown color | `ArgumentError` |
| `Color.LED.chip_options/1` | an unknown chip | `FunctionClauseError` |
| `Color.YCbCr.from_rgb/2`, `to_rgb/1` | an unknown variant | `KeyError` |
| `Color.YCbCr.from_rgb/2`, `to_rgb/1` | a channel that is not a number | `ArithmeticError` |
| `Color.XYZ.apply_bpc/3` | black points that are not numbers | `FunctionClauseError` |
| `Color.RGB.WorkingSpace.primaries/1` | an unknown working space | `KeyError` |
| `Color.ICC.Profile.to_xyz/2`, `from_xyz/2` | a value that is not a profile | `FunctionClauseError` |
| `Color.Tristimulus.reference_white/1`, `reference_white_tuple/1` | an unknown illuminant | `Color.UnknownIlluminantError` |
| `Color.ChromaticAdaptation.adaptation_matrix_list/5`, `ργβ/3` | an unknown illuminant | `Color.UnknownIlluminantError` |
| `Color.HSLuv.Gamut.get_bounds/1` | `l = 0` (its callers guard against it) | `ArithmeticError` |

## Return a wrong value on bad input

| Function | Bad input | Returns |
|---|---|---|
| `Color.SRGB.to_hex/1` | a `nil` channel | a hex string that reads the channel as 1.0 (`#ff0000` for `r: nil`) |
| `Color.Temperature.daylight/1` | a temperature outside 4000–25000 K | chromaticity off the daylight locus, such as negative `x` at 1000 K |
| `Color.Spectral.resample/2` | wavelengths and values of different lengths | values interpolated from the truncated pairs |
| `Color.Gamut.SVG.render/1` | an unknown working space in `:gamuts` | the diagram without it |
| `Color.Gamut.in_gamut?/2` | an unknown working space or an invalid color | `false`; a `{:error, _}` here would be truthy in an `if`, so it waits for `{:ok, boolean}` in 2.0 (Kip, 2026-12-12) |

## Ignore unknown option keys

Every function that returns a tagged tuple rejects an unknown option key with `Color.InvalidArgumentError`, and the palette constructors, `Color.Palette.sort/2`, `summarize/3` and `Color.Material.new/2` raise `Color.PaletteError` for one. These bare-value functions silently ignore an unknown key; they reject it when they move to tagged tuples. Confirmed on 2026-12-12.

| Module | Functions |
|---|---|
| `Color.Distance` | `delta_e_94/3`, `delta_e_2000/3`, `delta_e_cmc/3` |
| `Color.DesignTokens` | `encode/2`, `encode_token/2` |
| `Color.Tristimulus` | `reference_white/1`, `reference_white_tuple/1` |
| `Color.Gamut.Diagram` | `spectral_locus/2` |
| `Color.Gamut.SVG` | `render/1` |
| `Color.LED.RGBW`, `Color.LED.RGBWW` | `from_srgb/2` |
| `Color.Palette` | `semantic/3` |
| `Color.Palette.Cluster` | `from_colors/2`, `merge_until/3`, `representative/2` |
| `Color.Palette.Tonal`, `Color.Palette.ContrastScale` | `to_tokens/2`, `to_css/2`, `to_tailwind/2` |
| `Color.Palette.Theme`, `Color.Palette.Contrast` | `to_tokens/2` |

## Tasks

* [ ] **Move every function above to `{:ok, value} | {:error, exception}`** — with a bang variant where callers want the value, in color 2.0.

### Done

* [x] **Replace the palette `MatchError`s with `Color.PaletteError`** — the palette functions and `Color.Material` raise `Color.PaletteError` for every bad seed, color, gamut, token space and `semantic/3` input. 2026-12-12, v1.3.0.
