# Integrations Guide — Building Designer Tools on `Color`

This guide is for developers building design-adjacent tooling — Figma plugins, Style Dictionary transforms, Mix tasks that regenerate CSS token files from a brand colour, Phoenix LiveView dashboards for a design system, static-site generators that embed gamut diagrams, CI jobs that audit palette accessibility, and so on.

Everything the visualizer does is reachable programmatically. The visualizer is a *consumer* of the library's public API. You can generate a palette, export it in any supported format, and render a gamut diagram as SVG — all without going near a Plug router.

## The pieces

| Task | API |
|---|---|
| Generate a palette | `Color.Palette.tonal/2`, `theme/2`, `contrast/2`, `contrast_scale/2` |
| Generate semantic / categorical colours (success, danger, red, blue…) from a brand seed | `Color.Palette.semantic/3` |
| Export as CSS custom properties | `Color.Palette.Tonal.to_css/2`, `Color.Palette.ContrastScale.to_css/2` |
| Export as Tailwind config | `Color.Palette.Tonal.to_tailwind/2`, `Color.Palette.ContrastScale.to_tailwind/2` |
| Export as W3C DTCG tokens | `Color.Palette.Tonal.to_tokens/2`, `Color.Palette.Theme.to_tokens/2`, `Color.Palette.Contrast.to_tokens/2`, `Color.Palette.ContrastScale.to_tokens/2` |
| Encode JSON | `:json.encode/1` (Erlang built-in) |
| Check if a palette is inside a gamut | `Color.Palette.in_gamut?/2`, `Color.Palette.gamut_report/2` |
| Render a gamut diagram as SVG | `Color.Gamut.SVG.render/1` |
| Get raw gamut geometry | `Color.Gamut.Diagram.spectral_locus/2`, `triangle/2`, `planckian_locus/2`, `chromaticity/2` |
| Encode / decode individual colours as DTCG | `Color.DesignTokens.encode/2`, `decode/1` |

## Generating palettes

All four algorithms take the same shape — a seed colour and an options keyword list — and return a struct.

### Tonal scale (Tailwind-style)

```elixir
iex> palette = Color.Palette.tonal("#3b82f6", name: "blue")
iex> palette.name
"blue"
iex> palette.seed_stop
400
iex> palette.stops |> Map.keys() |> Enum.sort()
[50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]
```

The seed is placed, unchanged, at the stop nearest its lightness, which `:seed_stop` names.

See [the palette guide](palettes.md) for the algorithm's details and when each algorithm is the right choice.

### Theme (Material Design 3 style)

```elixir
theme = Color.Palette.theme("#3b82f6")

{:ok, primary} = Color.Palette.Theme.role(theme, :primary)
{:ok, on_surface_dark} = Color.Palette.Theme.role(theme, :on_surface, scheme: :dark)
```

### Contrast (Leonardo style)

```elixir
palette = Color.Palette.contrast("#3b82f6",
  background: "white",
  targets: [3.0, 4.5, 7.0, 10.0]
)

# Each stop records the target and the achieved contrast, and
# marks unreachable targets rather than silently falling back.
```

### Contrast-constrained tonal scale

```elixir
scale = Color.Palette.contrast_scale("#3b82f6",
  guarantee: {4.5, 500}
)

# Any two stops whose labels differ by 500 or more are guaranteed
# to contrast at least 4.5:1 against each other.
```

## Exporting to CSS custom properties

```elixir
iex> palette = Color.Palette.tonal("#3b82f6", name: "blue")
iex> css = Color.Palette.Tonal.to_css(palette)
iex> css |> String.split("\n") |> Enum.take(3)
[":root {", "  --blue-50: #f5f9ff;", "  --blue-100: #c4dcff;"]
```

Write the result wherever your build expects it:

```elixir
File.write!("priv/static/brand-tokens.css", css)
```

Both the declaration selector and the property name prefix are overridable:

```elixir
iex> palette = Color.Palette.tonal("#3b82f6", name: "blue")
iex> css = Color.Palette.Tonal.to_css(palette, selector: "[data-theme='light']", name: "brand")
iex> css |> String.split("\n") |> Enum.take(2)
["[data-theme='light'] {", "  --brand-50: #f5f9ff;"]
```

`Color.Palette.ContrastScale.to_css/2` has the same signature.

## Exporting to Tailwind CSS v4

Tailwind v4 uses CSS-native `@theme` blocks instead of JS config files. `to_tailwind/2` emits the `--color-*` namespace variables directly:

```elixir
iex> palette = Color.Palette.tonal("#ec4899", name: "pink")
iex> tailwind = Color.Palette.Tonal.to_tailwind(palette)
iex> tailwind |> String.split("\n") |> Enum.take(3)
["@theme {", "  --color-pink-50: #fff5f9;", "  --color-pink-100: #ffcce0;"]
```

Drop it into your Tailwind v4 CSS file and utilities like `bg-pink-500`, `text-pink-200`, etc. are immediately available:

```elixir
# Mix task: regenerate Tailwind theme from a brand colour
defmodule Mix.Tasks.Brand.Tailwind do
  use Mix.Task

  def run([hex]) do
    palette = Color.Palette.tonal(hex, name: "brand")
    css = Color.Palette.Tonal.to_tailwind(palette)

    File.write!("assets/brand-theme.css", css)
    Mix.shell().info("Regenerated Tailwind @theme block from #{hex}")
  end
end
```

## Exporting to W3C Design Tokens (DTCG)

All four palette types emit DTCG 2025.10 colour tokens.

```elixir
iex> palette = Color.Palette.tonal("#3b82f6", name: "blue")
iex> tokens = Color.Palette.Tonal.to_tokens(palette)
iex> tokens["blue"]["400"]["$type"]
"color"
iex> tokens["blue"]["400"]["$value"]["colorSpace"]
"oklch"
iex> tokens["blue"]["400"]["$value"]["hex"]
"#3b82f6"
```

Encode it as JSON and write it out for your token pipeline:

```elixir
File.write!("tokens/blue.json", :json.encode(tokens) |> IO.iodata_to_binary())
```

The default encoded space is Oklch — richer than sRGB and the modern standard — with a `"hex"` fallback for tools that don't yet speak Oklch. Override via `:space`:

```elixir
# Emit as sRGB for a stricter downstream tool
Color.Palette.Tonal.to_tokens(palette, space: Color.SRGB)
```

For **themes**, the export emits both the five tonal sub-palettes and a `role` group with Material 3 role tokens as **DTCG alias tokens** pointing at the underlying stops — so tools that resolve aliases get both layers:

```elixir
iex> theme = Color.Palette.theme("#3b82f6")
iex> tokens = Color.Palette.Theme.to_tokens(theme, scheme: :light)
iex> tokens["palette"]["primary"]["40"]["$value"]["colorSpace"]
"oklch"
iex> tokens["role"]["primary"]
%{"$type" => "color", "$value" => "{palette.primary.40}"}
```

## Rendering gamut diagrams as SVG

`Color.Gamut.SVG.render/1` returns a complete, styleable SVG string — no Plug, no browser, no Chrome necessary. Drop it into HTML, paste it into a blog post, attach it to a design review.

### Basic diagram

```elixir
svg = Color.Gamut.SVG.render(projection: :uv, gamuts: [:SRGB, :P3_D65])
File.write!("gamut.svg", svg)
```

### With a palette overlay

```elixir
palette = Color.Palette.tonal("#3b82f6")

svg =
  Color.Gamut.SVG.render(
    projection: :uv,
    gamuts: [:SRGB, :P3_D65, :Rec2020],
    palette: palette,
    seed: "#3b82f6",
    planckian: true
  )
```

The palette's stops are plotted as a chain of coloured dots — each dot has a `<title>` so browsers show its label and hex on hover. Use this to verify visually that every stop in a generated palette lives inside your target display space.

### Sizing and colour overrides

```elixir
Color.Gamut.SVG.render(
  width: 400,
  height: 300,
  gamut_colours: %{SRGB: "#000", P3_D65: "#888"}
)
```

### Accessing raw geometry

If you need the points directly — to render with a different library, embed in a PDF with `ChunkyPDF`, emit as PostScript, whatever — `Color.Gamut.Diagram` returns them as plain data:

```elixir
iex> [first | _] = Color.Gamut.Diagram.spectral_locus(:uv, step: 10)
iex> {first.wavelength, Float.round(first.u, 4), Float.round(first.v, 4)}
{380.0, 0.2569, 0.0165}

iex> Color.Gamut.Diagram.triangle(:SRGB, :uv) |> Map.keys() |> Enum.sort()
[:blue, :green, :red, :white]

iex> {:ok, point} = Color.Gamut.Diagram.chromaticity("#3b82f6", :uv)
iex> point |> Map.keys() |> Enum.sort()
[:u, :v]
```

## Semantic colours from a brand seed

Most design systems need a success green, a danger red, a warning amber, and an info blue — but every brand wants these to feel like siblings of the brand colour, not generic `#ff0000` / `#00ff00` stand-ins. `Color.Palette.semantic/3` synthesises them from one seed by rotating the hue to a canonical category centre while preserving the seed's lightness and chroma.

```elixir
iex> for category <- [:danger, :success, :warning, :info, :neutral] do
...>   {category, "#3b82f6" |> Color.Palette.semantic(category) |> Color.to_hex!()}
...> end
[danger: "#e24b49", success: "#18a332", warning: "#cf6500", info: "#0089ef", neutral: "#808893"]
```

Danger is a red, success a green and warning an orange at the seed's weight; info is a blue close to the seed's hue, and neutral a blue-tinted grey.

All five answers have the same perceptual lightness and a comparable chroma to the original brand seed — they feel like part of one coherent palette because they *are*. A pastel brand gets pastel semantics; a bold brand gets bold semantics.

Categories accepted are the semantic aliases `:success` / `:positive`, `:danger` / `:error` / `:destructive`, `:warning` / `:caution`, `:info` / `:information`, `:neutral`; or the raw hue names `:red`, `:orange`, `:yellow`, `:green`, `:teal`, `:blue`, `:purple`, `:pink`. `Color.Palette.semantic_categories/0` returns the full list at runtime.

The canonical workflow is to feed the semantic colour into any of the palette generators to produce a full scale:

```elixir
seed = "#3b82f6"

brand = Color.Palette.tonal(seed, name: "brand")
danger = Color.Palette.tonal(Color.Palette.semantic(seed, :danger), name: "danger")
success = Color.Palette.tonal(Color.Palette.semantic(seed, :success), name: "success")
warning = Color.Palette.tonal(Color.Palette.semantic(seed, :warning), name: "warning")

# All four scales now share the brand's "weight" — same chroma
# family, same lightness curve, different hues.
```

Options:

* `:chroma_factor` multiplies the seed's chroma before the output is built (default `1.0`). Use `0.5` for muted semantics on a maximal-contrast design; `0.0` produces a grey at the target hue.
* `:lightness` overrides the Oklch lightness (default: seed's). Useful when the seed is very dark or very light and you want the semantic colour at a more typical body-text lightness like `0.6`.
* `:gamut` chooses the target gamut to map into (default `:SRGB`).

## Gamut audits — CI checks for palette accessibility

When a palette is generated, our algorithms gamut-map every stop into the working space passed via `:gamut` (default `:SRGB`). But palettes often travel — generated against sRGB on a designer's MacBook, hand-edited by a colourist in Display P3, re-imported through a DTCG file, then deployed to users on devices that span every display gamut. A CI check that "this palette is still legal sRGB after every transformation" is exactly the kind of guard you want in a design-system pipeline.

`Color.Palette.in_gamut?/2` answers a single yes/no across every stop:

```elixir
palette = Color.Palette.tonal("#3b82f6")

if Color.Palette.in_gamut?(palette, :SRGB) do
  :ok
else
  raise "Brand palette has escaped sRGB"
end
```

Need to know **which** stops failed? Use `gamut_report/2`:

```elixir
report = Color.Palette.gamut_report(palette, :SRGB)
# %{
#   working_space: :SRGB,
#   in_gamut?: false,
#   stops: [%{label: 50, color: ..., in_gamut?: true}, ...],
#   out_of_gamut: [%{label: 700, color: ..., in_gamut?: false}, ...]
# }

for %{label: l, color: c} <- report.out_of_gamut do
  IO.puts("Stop #{l} (#{Color.to_hex!(c)}) is outside sRGB")
end
```

Both functions dispatch on palette type — they work uniformly across `Tonal`, `Theme`, `Contrast`, and `ContrastScale`. For `Theme`, `gamut_report/2` returns the breakdown per sub-palette under `:sub_palettes` plus a flat `:out_of_gamut` list with `:sub_palette` keys for actionable failures.

A complete Mix task you can wire into CI:

```elixir
defmodule Mix.Tasks.Brand.Audit do
  use Mix.Task

  @shortdoc "Fails the build if the brand palette has escaped a target gamut"

  def run([hex | rest]) do
    target = case rest do
      [name] -> String.to_existing_atom(name)
      _ -> :SRGB
    end

    report = Color.Palette.tonal(hex) |> Color.Palette.gamut_report(target)

    if report.in_gamut? do
      Mix.shell().info("✓ Palette is fully inside #{target}")
    else
      bad = Enum.map(report.out_of_gamut, fn %{label: l, color: c} ->
        "  - stop #{l} (#{Color.to_hex!(c)})"
      end)

      Mix.raise("✗ Palette has #{length(report.out_of_gamut)} stops outside #{target}:\n" <>
                Enum.join(bad, "\n"))
    end
  end
end
```

Run it in CI as `mix brand.audit "#3b82f6" SRGB`. Non-zero exit on failure with a clear list of which stops broke.

## Decoding external Design Tokens

If you're importing a DTCG token file from Figma, Style Dictionary, or another tool, decode individual colour tokens back into `Color.*` structs:

```elixir
raw = File.read!("incoming-tokens.json") |> :json.decode()
token = raw["color"]["primary"]

case Color.DesignTokens.decode(token) do
  {:ok, %Color.Oklch{} = oklch} ->
    # use it
    Color.to_hex!(oklch)

  {:error, %Color.DesignTokensDecodeError{reason: :alias_not_resolved}} ->
    # the caller has the full token tree, resolve and retry
    :needs_resolution

  {:error, e} ->
    IO.warn("unsupported: #{Exception.message(e)}")
end
```

The decoder rejects DTCG alias tokens (`{path.to.token}`) because resolving them requires the full token tree. Resolve aliases in the caller, then hand the final `$value` map here.

## A complete worked example

A Mix task that takes a brand hex, writes CSS, Tailwind, DTCG JSON, and a gamut SVG:

```elixir
defmodule Mix.Tasks.Brand.Generate do
  use Mix.Task

  @shortdoc "Regenerates brand palette artifacts from a single seed"

  def run([hex]) do
    palette = Color.Palette.tonal(hex, name: "brand")
    File.mkdir_p!("priv/brand")

    # 1. CSS custom properties
    File.write!(
      "priv/brand/brand.css",
      Color.Palette.Tonal.to_css(palette)
    )

    # 2. Tailwind config fragment
    File.write!(
      "priv/brand/brand.tailwind.js",
      Color.Palette.Tonal.to_tailwind(palette)
    )

    # 3. DTCG tokens
    tokens = Color.Palette.Tonal.to_tokens(palette)

    File.write!(
      "priv/brand/brand.tokens.json",
      :json.encode(tokens) |> IO.iodata_to_binary()
    )

    # 4. Gamut diagram showing palette coverage across common spaces
    svg =
      Color.Gamut.SVG.render(
        projection: :uv,
        gamuts: [:SRGB, :P3_D65, :Rec2020],
        palette: palette,
        seed: hex,
        planckian: true
      )

    File.write!("priv/brand/brand.gamut.svg", svg)

    Mix.shell().info("Wrote brand artifacts for #{hex}")
  end
end
```

Run it with `mix brand.generate "#3b82f6"` and you have four coordinated artefacts ready to ship.

## When to reach for what

| You're building… | Reach for |
|---|---|
| A design-token pipeline that feeds Figma / Style Dictionary | `to_tokens/2` + `:json` |
| A live theme editor for a customer-branded SaaS | `to_css/2` + LiveView |
| A Tailwind-only site with generated brand colours | `to_tailwind/2` + a Mix task |
| A documentation site for a design system | `Color.Gamut.SVG.render/1` for gamut plots + `to_tokens/2` for reference |
| A CI check that a palette stays inside sRGB | `Color.Palette.in_gamut?/2` + `gamut_report/2` |
| A custom diagram renderer (PDF, PostScript, Canvas) | `Color.Gamut.Diagram.spectral_locus/2` + `triangle/2` |
| Ingesting a DTCG file from Figma | `Color.DesignTokens.decode/1` |

## Related

* [Palette guide](palettes.md) — background on the four palette algorithms.
* [Visualizer guide](visualizer.md) — the web UI this guide's APIs back.
* [`Color.Palette`](https://hexdocs.pm/color/Color.Palette.html) — palette API.
* [`Color.DesignTokens`](https://hexdocs.pm/color/Color.DesignTokens.html) — individual-colour DTCG codec.
* [`Color.Gamut.SVG`](https://hexdocs.pm/color/Color.Gamut.SVG.html) — SVG renderer.
* [`Color.Gamut.Diagram`](https://hexdocs.pm/color/Color.Gamut.Diagram.html) — raw geometric data.
