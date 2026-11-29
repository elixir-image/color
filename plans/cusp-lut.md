# Cusp LUT

**Status:** planning, 2026-11-30

Precompute the OKLCH **cusp** (maximum-chroma point at the gamut boundary) per hue and per gamut, and use it to replace the per-call chroma binary searches in palette generation. Also opens the door to Wijffelaars-style triangle-shaped ramps (see `plans/bezier-ramps.md` once that exists) and a cusp-relative expression of `:chroma_ceiling`.

## Problem

Every palette algorithm in this library searches the gamut boundary on every stop, every call:

* [`Color.Palette.Tonal.max_chroma_at/3`](lib/color/palette/tonal.ex:519) binary-searches OKLCH chroma for each stop when `:chroma_ceiling` is below 1.0 (25 iterations).

* [`Color.Palette.Contrast`](lib/color/palette/contrast.ex:379) and [`Color.Palette.ContrastScale`](lib/color/palette/contrast_scale.ex:459) call `Color.Gamut.to_gamut/3` for every binary-search probe (24 iterations × ~12 stops).

* [`Color.Palette.Theme`](lib/color/palette/theme.ex:461) calls `Color.Gamut.to_gamut/3` when resolving the seed chroma.

* [`Color.Gamut.to_gamut/3`](lib/color/gamut.ex:138) itself binary-searches OKLCH chroma per call.

For a 13-stop tonal scale with a chroma ceiling, that is ~325 gamut probes; a Material theme (5 scales) is ~1,625. All of the probes are rediscovering the same facts: *for this hue in this gamut, where is the boundary?*

The cusp — the (L, C) pair that gives maximum C for a hue — fully describes the hue's gamut cross-section. With the cusp known, `max_chroma(L, H, gamut)` is two linear segments through the triangle (black, cusp, white) and needs no iteration.

## Decision

Add `Color.Gamut.Cusp`, a compile-time-generated LUT keyed by (gamut, hue). Rewrite the hot paths in the palette modules to consult it. Keep `Color.Gamut.to_gamut/3` as the correctness reference; it uses the full CSS Color 4 algorithm and is what tests compare against. The cusp path is a fast approximation whose error is bounded by hue-step granularity (initial target: 1°).

## Shape of the API

```elixir
Color.Gamut.Cusp.cusp(hue, gamut)         # {l, c}, interpolated between the two nearest table rows
Color.Gamut.Cusp.max_chroma(l, h, gamut)  # chroma on the triangle boundary at (l, h)
Color.Gamut.Cusp.in_gamut?(l, c, h, gamut)
```

Gamuts covered: `:SRGB`, `:DisplayP3`, `:Rec2020` — whichever `Color.Gamut.to_gamut/3` already supports. The table itself is built by a `mix color.cusp.build` task that runs the existing `Color.Gamut.to_gamut/3` once per (hue, gamut) and writes a `priv/cusp_lut.bin` the module reads via `@external_resource` at compile time. Not a runtime download — the LUT is part of the package.

## Tasks

* [ ] **Confirm gamut coverage.** Check which gamuts `Color.Gamut.to_gamut/3` supports; the LUT covers all of them. Verify by reading `lib/color/gamut.ex`.

* [ ] **Pick the hue step.** 1° (360 entries × G gamuts × 2 floats ≈ 6 KB × G) is the default; benchmark a reference tonal scale at 1° and 0.5° against the reference binary-search output and pick whichever keeps max chroma error below 1% in OKLCH units. Document the number in the moduledoc.

* [ ] **Write `mix color.cusp.build`.** Iterates hue 0..359 (or 0..359.5), calls `Color.Gamut.to_gamut/3` with a saturated probe at that hue to find the cusp, writes `priv/cusp_lut.bin`. Checked in; not regenerated at install time. Add `priv/cusp_lut.bin` to `package.files`.

* [ ] **Add `Color.Gamut.Cusp`.** Loads the LUT at compile time with `@external_resource`. Exports `cusp/2`, `max_chroma/3`, `in_gamut?/4`. Interpolates linearly between adjacent hue rows.

* [ ] **Rewire `Color.Palette.Tonal.max_chroma_at/3`** to call `Color.Gamut.Cusp.max_chroma/3` directly. Delete the private binary search.

* [ ] **Rewire `Color.Palette.Contrast` and `Color.Palette.ContrastScale`** where they probe the gamut only to find the chroma ceiling for a given (L, H). The outer contrast binary search stays.

* [ ] **Bench before / after** on tonal (13 stops), theme (5 × 13 stops), contrast_scale (12 stops). Expected speedup: an order of magnitude for `tonal`, more for `theme`. Record in the module doc.

* [ ] **Tests.** Property test: for every (L ∈ 0.05..0.95 step 0.05, H ∈ 0..355 step 5, gamut), `Color.Gamut.Cusp.max_chroma(l, h, gamut)` matches `Color.Gamut.to_gamut/3`'s boundary within the error budget from task 2. Doctest for each public function.

* [ ] **Decide on `to_gamut` fast path.** Separate turn. A cusp-based `to_gamut` is an approximation; whether to expose it as `Color.Gamut.to_gamut(color, gamut, method: :cusp)` or keep the cusp path internal to the palette modules is a call for the follow-up. Default stays CSS Color 4.

## Out of scope

* Bézier-shaped ramps through the (black, cusp, white) triangle. The LUT is a prerequisite for that work; the ramp shape itself is a separate plan.

* Cusp-relative expression of `:chroma_ceiling` (e.g. `chroma_ceiling: {:cusp_fraction, 0.8}`). Falls out of the LUT trivially, but the API choice belongs with the Bézier-ramp work.

* An inverse-solve `fit_seed: :exact` option. Unrelated to the LUT.
