# Asymmetric chroma scaling

**Status:** planning, 2026-11-30

Replace the symmetric `sin(π·L)` chroma damping in `Color.Palette.Tonal` with an **asymmetric scaling** borrowed from `dittoTones`: linear below the reference chroma, power-curve above. The saturated end of the ramp stops blowing out against the gamut boundary without flattening the mid-tones.

## Problem

[`Color.Palette.Tonal`](lib/color/palette/tonal.ex) damps chroma with `C(L) = C_seed × sin(π·L)`. The curve is smooth and tapers to zero at both ends, which is what tints near white and shades near black need to stay in gamut. It has two drawbacks:

1. **Symmetric.** It treats the light and dark ends the same, but the human-visible problem is not symmetric. Near-white stops carry chroma poorly (yellow cusps aside); near-black stops can carry considerably more. `sin(π·L)` wastes chroma at the dark end and still lets the lighter saturated stops ride the gamut boundary.

2. **Reference-agnostic.** Where the seed is already less chromatic than a reference curve's own chroma at that lightness, damping anything at all is wrong — the ramp should scale up to meet the reference. Where the seed is more chromatic than the reference, damping should kick in sharply to avoid blowing out.

`dittoTones` splits the two cases:

* **Below the reference** (`c_seed < c_ref` at the matched stop): linear scaling. `C(L) = c_ref(L) × (c_seed / c_ref(matched_L))`. The ramp follows the reference's shape with a constant multiplier.

* **Above the reference** (`c_seed > c_ref` at the matched stop): a power curve. `C(L) = c_ref(L) × (c_seed / c_ref(matched_L)) ^ γ(L)`, with γ rising near the gamut boundary. The saturated end bends down before it clips.

## Decision

Add an `:chroma_shape` option to `Color.Palette.Tonal.new/2` that selects between the current `:sin` curve (default) and the new `:asymmetric` curve. The asymmetric curve needs a reference chroma profile — for `Tonal.new/2` this is the seed's own chroma at the midpoint (making it a self-referential damping that falls back to behaviour close to `:sin` but with the power-curve asymmetry); for `Tonal.from_reference/2,3` (see `plans/reference-ramp-dna.md`) it is the reference's own chroma curve.

The two features are useful independently: asymmetric damping improves the default `Tonal.new/2`, and the `from_reference` work picks it up when it lands. Either plan can ship first.

## Shape of the API

```elixir
Color.Palette.Tonal.new("#3b82f6", chroma_shape: :asymmetric)
Color.Palette.Tonal.new("#3b82f6", chroma_shape: :sin)        # default, current behaviour
```

No new public types. The damping function is private and chosen at build time by the option. The option is forwarded to `Color.Palette.Theme` and `Color.Palette.ContrastScale` where they build sub-scales.

## Tasks

* [ ] **Define the asymmetric curve.** Pin down γ(L) — a monotone function of distance to the nearest cusp, or a simpler monotone function of L. Benchmark three candidates (constant γ, γ = 1 + k·L, γ = 1 + k·cusp_distance) on five seeds × sRGB and pick the one with the lowest post-gamut-map chroma loss. Record the choice in the moduledoc.

* [ ] **Reference chroma.** For `Tonal.new/2` the reference is a pair of (l, c) anchors — the seed itself and `sin(π·L)` at the midpoint. Keep the function signature narrow: `damp_chroma(l, c_seed, c_ref_at_match, matched_l, shape)`.

* [ ] **Implement in `tonal.ex`.** Add the private `damp_chroma_asymmetric/4` next to the existing damping; the clause group stays contiguous (per the style rule). Select on the `:chroma_shape` option.

* [ ] **Forward the option** through `Color.Palette.Theme` (five sub-scales) and `Color.Palette.ContrastScale` (hue and chroma held approximately constant — the new shape affects the "approximately" bit).

* [ ] **Tests.** Doctest for `chroma_shape: :asymmetric`. Property test: for a saturated seed near the gamut boundary, the asymmetric curve's maximum post-gamut-map chroma is ≥ the `:sin` curve's maximum, i.e. we are not throwing chroma away. Property test: at low seed chroma, the two curves agree within a small epsilon (the damping is moot when there is nothing to damp).

* [ ] **Document the trade-off** in the moduledoc: `:sin` is predictable and symmetric; `:asymmetric` extracts more chroma at the dark end and is less likely to clip at the light end, at the cost of a less-smooth shape.

## Out of scope

* **Reference-ramp-driven chroma.** `Tonal.from_reference/2,3` will pass the reference's own chroma curve as `c_ref`, but that wiring belongs in `plans/reference-ramp-dna.md`, not here.

* **Cusp-aware γ.** Making γ(L) a function of distance to the hue's cusp is a better model and will become trivial once `plans/cusp-lut.md` lands. For this plan, pick the best non-cusp γ; swap to cusp-aware γ in a follow-up once the LUT is available.

* **Changing the default.** `:sin` stays the default. Flip only after `:asymmetric` has been in a release and feedback is positive.
