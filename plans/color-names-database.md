# Color names database

**Status:** planning, 2026-11-30

Add `Color.Names` — a pluggable named-colour lookup and reverse-lookup surface — and ship Meodai's `color-name-list` (~32,000 names, MIT) as a bundled collection alongside the existing 148-entry CSS set. Keep [`Color.CSS.Names`](lib/color/css/css_names.ex) exactly as it is: it is the CSS Color 4 spec surface and must stay authoritative for CSS output.

## Problem

[`Color.CSS.Names.nearest/1`](lib/color/css/css_names.ex:288) answers "what is this colour closest to?" against the 148 CSS names. It is useful for building a CSS value, less useful for a design-tool prompt, a palette-naming UX, or an accessibility label where "cornflowerblue" is less helpful than "Spring Frost" or "Salmon Pink".

Meodai's [`meodai/color-names`](https://github.com/meodai/color-names) ships a curated 32,004-name list (MIT) that is widely used for exactly this kind of reverse lookup, plus two smaller subsets — `bestOf` (hand-picked for evocative names) and `short` (one-word). It has no spatial index of its own, but at 32k entries a linear OKLab scan is still comfortably under a millisecond and fine for most call patterns.

The two surfaces are different:

* **CSS names** — a frozen spec, 148 entries, authoritative for CSS output. Changing it is a CSS change, not our call.

* **Expressive names** — a curated database of thousands, useful for reverse lookup only. Grows and churns over time; we pin a version.

They shouldn't share a module.

## Decision

Add `Color.Names` as a new top-level module with **pluggable collections**:

```elixir
Color.Names.list()                                  # [:css, :colornames, :colornames_best_of, :colornames_short]
Color.Names.lookup(:css, "cornflowerblue")          # {:ok, %Color.SRGB{...}}
Color.Names.lookup(:colornames, "Spring Frost")     # {:ok, %Color.SRGB{...}}
Color.Names.nearest(color, collection: :colornames) # {:ok, {name, %Color.SRGB{...}, delta_e}}
Color.Names.nearest_n(color, 5, collection: :colornames_best_of)
Color.Names.known?(:colornames, "Spring Frost")
```

`Color.CSS.Names` stays. `Color.Names.lookup(:css, …)` delegates to it, so there is one place to call for name lookup regardless of collection. No existing consumer of `Color.CSS.Names` breaks.

The ~32k dataset is too big for a module attribute — it would slow compilation and bloat the beam. Ship it as `priv/colornames.etf` (Erlang term format, compressed), loaded lazily on first `Color.Names` call into `:persistent_term` keyed by collection. The `bestOf` and `short` subsets are small enough (hundreds to low thousands) to inline as module attributes if they end up on a hot path; start with the same `priv/*.etf` + `:persistent_term` shape and optimise only if benchmarks ask for it.

Nearest-match search is linear OKLab Δ over the collection, parallelised across scheduler cores for the full list via `Task.async_stream/3`. Benchmark first; ship a k-d tree in OKLab space only if linear scan does not meet a 5 ms budget for the full list.

## Shape of the API

```elixir
# One collection, one call shape.
Color.Names.nearest(color, collection: :css)                 # {:ok, {"cornflowerblue", %SRGB{...}, 2.4}}
Color.Names.nearest(color, collection: :colornames)          # {:ok, {"Spring Frost", %SRGB{...}, 0.8}}

# N nearest matches. Useful for a design-tool prompt or an auto-completer.
Color.Names.nearest_n(color, 10, collection: :colornames_best_of)

# Known-at-build-time collection list.
Color.Names.list()
Color.Names.size(:colornames)           # 32_004 (or whatever the pinned version has)

# Attribution — the data carries a licence that needs surfacing.
Color.Names.attribution(:colornames)    # %{source: "meodai/color-names", version: "...", licence: "MIT", url: "..."}
```

Defaults: `collection: :css` keeps the reverse-lookup behaviour of `Color.CSS.Names.nearest/1` for anyone who was relying on it.

## Tasks

* [ ] **`mix color.names.update`.** Build task that fetches `https://unpkg.com/color-name-list@<version>/dist/colornames.csv`, `colornames.bestof.csv` and `colornames.short.csv` for a pinned version, verifies a committed checksum, normalises encoding (typographic apostrophes `’` → `'` only if downstream ASCII-only consumers ask for it; otherwise preserve), and writes `priv/colornames.etf`, `priv/colornames_best_of.etf`, `priv/colornames_short.etf`. Not run on install; the `.etf` files are checked in with a banner comment recording source URL, version and date. Add the files to `package.files` in `mix.exs`.

* [ ] **`Color.Names` module.** Public functions `list/0`, `size/1`, `lookup/2`, `known?/2`, `nearest/2`, `nearest_n/3`, `attribution/1`. `:css` delegates to `Color.CSS.Names` for lookup/known. Loads each `priv/*.etf` lazily into `:persistent_term` on first access; one entry per collection, read-mostly.

* [ ] **Nearest match.** Linear OKLab Δ over the collection. For `:colornames` (32k), parallelise with `Task.async_stream/3` across scheduler cores. Benchmark against a single-process linear scan on small- and large-batch call patterns; drop the parallelisation if the overhead wins.

* [ ] **Benchmark and decide on a k-d tree.** If a batched benchmark (1,000 lookups against the full list) misses a 5 ms-per-lookup budget, add `Color.Names.Index` — a k-d tree in OKLab space, compiled at the same time as the `.etf`. If the budget is met, defer.

* [ ] **LICENCE.md entry.** Add the `color-name-list` MIT notice with attribution to Meodai, under `# Bundled third-party data`. Add `MIT` to `mix.exs` `:licenses` if it is not already there (CSS names are not licensed data; this is the first bundled third-party data in the package).

* [ ] **Tests.** Doctest for each public function. Property test: for every CSS name, `Color.Names.nearest(Color.CSS.Names.lookup(name), collection: :css)` returns that same name. Smoke test on `:colornames`: a handful of hand-picked colours map to the expected name (seeded from the upstream README's own examples). Round-trip test: `lookup/2` then `nearest/2` with the same collection returns the original name for every entry (expensive on 32k — run under `:expensive` tag).

* [ ] **Attribution surface.** `Color.Names.attribution(:colornames)` returns a struct with source URL, pinned version, checksum, upstream licence and the date the `.etf` was built. This is how downstream consumers show "names provided by …" credit in a UI.

* [ ] **Docs.** A guide under `guides/` — "Naming colours" — that walks through the four collections, when to use each, how to add a custom one at runtime (next task), and the licence note.

* [ ] **Runtime-registered collections.** `Color.Names.register(name, entries, attribution)` adds a collection at runtime, keyed in `:persistent_term`. Lets a consumer bundle their own house palette ("Acme Blue 500" → …) and reverse-lookup against it. Small API, lands with the main module; a user-supplied collection does not need to satisfy the uniqueness or trademark rules the upstream does.

## Out of scope

* **Multi-language name variants.** The upstream is English only; names drawn from Japanese, Māori, Hindi sources are transliterated into English. Localised names are a separate project — probably sits in a `color_names_i18n` sub-package if ever wanted, so this library does not force a Localize dependency.

* **An API client for `api.color.pizza`.** Shipping the data bundled in `priv/` makes the service unnecessary. If a consumer wants always-up-to-date names, they can call the service themselves; we do not wrap it.

* **Fuzzy / prefix search.** `Color.Names.nearest/2` is colour-distance only. Text search (user types "sprin…" and wants "Spring Frost") belongs in a different module and is not on the roadmap. Note it in the docs so it does not get mistaken for a gap.

* **Changing `Color.CSS.Names`.** It stays as the CSS Color 4 spec surface. No reverse-lookup collection replaces it.

* **Trademark cleanup.** Upstream has a policy against brand names and a protected-targets list; we trust that and surface the licence. We do not re-audit 32k names.
