# Reference-ramp DNA

**Status:** planning, 2026-11-30

Shape a `Color.Palette.Tonal` ramp from the **measured lightness and chroma curve of a published design system** (Tailwind v4, Tailwind v3, Radix, Flexoki, Shoelace, Material 3, Open Color), with the seed fitted onto that curve by piecewise-linear lightness remap. Replaces the single formula-driven tonal shape with a choice of named reference "DNAs", borrowed from Meodai's `dittoTones`.

## Problem

`Color.Palette.Tonal` today produces one shape: equal lightness steps with `sin(π·L)` chroma damping and optional Hunt-effect hue drift. That is a fine *generic* ramp, but it is nobody's house style. A consumer who wants their brand palette to feel like Tailwind, Radix or Material cannot get there from here without laying out the stops by hand.

`dittoTones` takes a different angle: it ships the measured OKLCH curves of ten well-known design systems and matches an input colour to one of them, then transfers that system's lightness and chroma shape onto the seed. The output is still generated, but the shape is empirical.

Three ideas fall out of the same work:

1. **Reference curves as data.** A bundled table of `name → [{label, l, c_offset}]` entries, one row per reference stop, extracted once from each system's published tokens.

2. **Piecewise-linear lightness anchor.** The seed matches its nearest reference stop by OKLCH distance, then the ramp's lightness is remapped so that stop lands on the seed's L *exactly*, by two linear segments: `L_seed=0 → L_matched=seed.L` and `L_matched=seed.L → L_seed=1 → 1`. Light stops do not clip to white.

3. **Provenance metadata.** The returned struct carries `method: :exact | :single | :blend`, the matched reference name, the OKLCH distance to the match, and (for blends) the two nearest references and their weights.

## Decision

Add `Color.Palette.Reference` holding the DNA tables, and `Color.Palette.Tonal.from_reference(seed, reference, options)` as a new entry point alongside `Color.Palette.Tonal.new/2`. Keep the existing formula-driven `new/2` as the default — this is an alternative shape, not a replacement.

Blending (`:blend` method — mix two references in OKLab when the seed sits between them) is deferred; it is a second input source and a larger surface. Shipping `:single` (nearest reference) and `:exact` (seed coincides with a reference stop) covers most of the value.

## Shape of the API

```elixir
Color.Palette.Tonal.from_reference("#3b82f6", :tailwind_v4)
# => %Color.Palette.Tonal{
#      stops: [%{label: 50, color: %SRGB{...}, l: 0.985, c: 0.013, h: 251.0}, ...],
#      reference: :tailwind_v4,
#      matched_stop: 500,
#      method: :single,
#      diff: 0.042,
#      ...
#    }

Color.Palette.Reference.list()                 # [:tailwind_v4, :tailwind_v3, :radix, :flexoki, :shoelace, :material_3, :open_color]
Color.Palette.Reference.curve(:tailwind_v4)    # [%{label: 50, l: ..., c: ..., h_offset: ...}, ...]
```

`from_reference/3` options: `:stops` (defaults to the reference's own labels), `:fit_seed` (`:exact` / `:nearest`; default `:exact`), `:gamut` (default `:SRGB`), `:preserve_hue_offsets` (default `false`; when `true`, the reference's per-stop hue drift is kept — Tailwind blues drift toward purple in the darks, which is a data-driven Hunt-effect alternative).

## Tasks

* [ ] **Extract reference curves.** Fetch each design system's tokens (CSS variables, published JSON, or scraped from their docs) and reduce each stop to `%{label: _, l: _, c: _, h: _}` in OKLCH. One-off script in `scripts/` that writes `priv/reference_ramps.exs` — not a runtime fetch. Checked in. Candidates to start with: Tailwind v4, Radix, Material 3; add Flexoki, Shoelace, Tailwind v3, Open Color in a follow-up.

* [ ] **Document the extraction method.** Record source URL, version/commit, extraction date, and any normalisation in a header comment in `priv/reference_ramps.exs`. Design systems change their tokens; the LUT needs provenance.

* [ ] **Add `Color.Palette.Reference`.** Public functions `list/0`, `curve/1`, `curve!/1`. Loads at compile time from `priv/reference_ramps.exs`. Each curve is a struct with `name`, `source_url`, `extracted_on`, `stops` (list of `%{label, l, c, h_offset}`).

* [ ] **Add `Color.Palette.Tonal.from_reference/2,3`.** New clause alongside `new/2`. Finds the nearest reference stop to the seed by OKLCH Euclidean distance, computes the piecewise-linear L remap, applies it to each reference stop, then applies the seed's hue (plus optional per-stop offset). Gamut-maps as usual. Returns the struct with the new fields filled in.

* [ ] **Asymmetric chroma scaling.** Where the seed's chroma is above the matched reference's chroma, scale with a power curve; below, scale linearly. See `plans/asymmetric-chroma-scaling.md`. That plan can land independently; `from_reference` picks it up if it is in place, falls back to linear otherwise.

* [ ] **Provenance fields on the struct.** `reference`, `matched_stop`, `matched_label`, `method`, `diff`. `blend_with` and `weights` are reserved for the deferred `:blend` method and are `nil` for now.

* [ ] **Tests.** Doctest per public function. Snapshot test: for each reference, `from_reference(matched_colour)` reproduces the reference's own stops (modulo floating point) when the seed is one of the reference's own stops.

* [ ] **Docs.** A guide under `guides/` showing seed → palette in each of the bundled references, with hex and OKLCH side by side. Include a side-by-side with the formula-driven `new/2` for comparison.

## Out of scope

* **Two-ramp blending (`:blend`).** Needs a second input source and a weighted mix in OKLab. Defer; opens a design question of its own (what the two references *are* at each stop). Add as a follow-up plan once `:single` is shipped and consumers ask for it.

* **User-supplied reference ramps.** The curve table is hex-package-only for now. A `Color.Palette.Reference.register/2` for a custom ramp at runtime is a small addition but changes nothing about the algorithm; leave it for when someone asks.

* **Extraction automation.** The `scripts/` extractor is one-shot per reference. Rebuilding `priv/reference_ramps.exs` on a design-system release is a manual step; the comment at the top records the version so we know when it is stale.

* **The cusp LUT.** Unrelated — the DNA ramp is shaped from reference data, not from the gamut shell. `from_reference` still calls `Color.Gamut.to_gamut/3` at the end, and benefits from the cusp LUT once that lands, but neither plan depends on the other.
