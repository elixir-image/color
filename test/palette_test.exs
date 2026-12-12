defmodule Color.PaletteTest do
  use ExUnit.Case, async: true

  doctest Color.Palette
  doctest Color.Palette.Tonal
  doctest Color.Palette.Theme
  doctest Color.Palette.Contrast
  doctest Color.Palette.ContrastScale
  doctest Color.Palette.Sort
  doctest Color.Palette.Cluster
  doctest Color.Palette.Summarize
  doctest Color.Material

  alias Color.Material
  alias Color.Palette
  alias Color.Palette.Contrast
  alias Color.Palette.ContrastScale
  alias Color.Palette.Sort
  alias Color.Palette.Theme
  alias Color.Palette.Tonal

  describe "Tonal.new/2 — basic" do
    test "default Tailwind stops" do
      palette = Tonal.new("#3b82f6")

      assert Enum.sort(Map.keys(palette.stops)) ==
               [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]
    end

    test "stores seed and resolves seed_stop to a present label" do
      palette = Tonal.new("#3b82f6")

      assert %Color.SRGB{} = palette.seed
      assert palette.seed_stop in Map.keys(palette.stops)
    end

    test "the seed_stop holds the seed exactly" do
      {:ok, seed} = Color.new("#3b82f6")
      palette = Tonal.new(seed)

      assert Map.fetch!(palette.stops, palette.seed_stop) == seed
    end

    test "name is stored when given" do
      assert Tonal.new("#3b82f6", name: "brand").name == "brand"
      assert is_nil(Tonal.new("#3b82f6").name)
    end
  end

  describe "Tonal.new/2 — custom stops" do
    test "respects a custom integer stop list" do
      palette = Tonal.new("#3b82f6", stops: [1, 2, 3, 4, 5])
      assert Enum.sort(Map.keys(palette.stops)) == [1, 2, 3, 4, 5]
    end

    test "respects atom labels" do
      palette = Tonal.new("#3b82f6", stops: [:lightest, :light, :mid, :dark, :darkest])
      assert :mid in Map.keys(palette.stops)
    end

    test "single stop sits at the midpoint and equals the seed" do
      {:ok, seed} = Color.new("#3b82f6")
      palette = Tonal.new(seed, stops: [:only])
      assert palette.seed_stop == :only
      assert Map.fetch!(palette.stops, :only) == seed
    end
  end

  describe "Tonal.new/2 — algorithm properties" do
    test "lightness is monotonically decreasing across the default stops" do
      palette = Tonal.new("#3b82f6")

      lightnesses =
        for label <- Tonal.labels(palette) do
          {:ok, oklch} = Color.convert(Map.fetch!(palette.stops, label), Color.Oklch)
          oklch.l
        end

      Enum.zip(lightnesses, tl(lightnesses))
      |> Enum.each(fn {a, b} ->
        assert a > b, "expected lightness to decrease, got #{a} -> #{b}"
      end)
    end

    test "every generated stop is in sRGB gamut" do
      palette = Tonal.new("#ff00aa")

      for {_label, color} <- palette.stops do
        assert Color.Gamut.in_gamut?(color, :SRGB), "stop #{inspect(color)} out of sRGB gamut"
      end
    end

    test "preserves alpha from the seed" do
      {:ok, seed} = Color.new([0.2, 0.5, 0.95, 0.5])
      palette = Tonal.new(seed)

      assert Map.fetch!(palette.stops, palette.seed_stop).alpha == 0.5
    end

    test "hue_drift shifts hues at the extremes" do
      flat = Tonal.new("#3b82f6", hue_drift: false)
      drifted = Tonal.new("#3b82f6", hue_drift: true)

      {:ok, flat_200} = Color.convert(Map.fetch!(flat.stops, 200), Color.Oklch)
      {:ok, drift_200} = Color.convert(Map.fetch!(drifted.stops, 200), Color.Oklch)
      {:ok, flat_800} = Color.convert(Map.fetch!(flat.stops, 800), Color.Oklch)
      {:ok, drift_800} = Color.convert(Map.fetch!(drifted.stops, 800), Color.Oklch)

      # Drifted hues should differ from flat at both extremes, and
      # the direction of drift should be opposite at light vs dark.
      assert flat_200.h != drift_200.h
      assert flat_800.h != drift_800.h
    end

    test "custom anchors produce lighter / darker extremes" do
      tight = Tonal.new("#3b82f6", light_anchor: 0.85, dark_anchor: 0.30)
      wide = Tonal.new("#3b82f6", light_anchor: 0.99, dark_anchor: 0.05)

      {:ok, tight_50} = Color.convert(Map.fetch!(tight.stops, 50), Color.Oklch)
      {:ok, wide_50} = Color.convert(Map.fetch!(wide.stops, 50), Color.Oklch)

      assert tight_50.l < wide_50.l
    end

    test "achromatic seed produces an achromatic ramp" do
      palette = Tonal.new("#808080")

      for {_label, color} <- palette.stops do
        # All channels approximately equal.
        assert_in_delta color.r, color.g, 1.0e-3
        assert_in_delta color.g, color.b, 1.0e-3
      end
    end
  end

  describe "Tonal.fetch/2 and labels/1" do
    test "fetch returns the colour for a known label" do
      palette = Tonal.new("#3b82f6")
      assert {:ok, %Color.SRGB{}} = Tonal.fetch(palette, 500)
    end

    test "fetch returns :error for unknown labels" do
      palette = Tonal.new("#3b82f6")
      assert :error == Tonal.fetch(palette, :missing)
    end

    test "labels/1 returns stops in generation order" do
      palette = Tonal.new("#3b82f6", stops: [10, 20, 30])
      assert Tonal.labels(palette) == [10, 20, 30]
    end
  end

  describe "Tonal.new/2 — option validation" do
    test "rejects unknown options" do
      assert_raise Color.PaletteError, ~r/unknown_option/, fn ->
        Tonal.new("#3b82f6", nonsense: true)
      end
    end

    test "rejects empty stop list" do
      assert_raise Color.PaletteError, ~r/empty_stops/, fn ->
        Tonal.new("#3b82f6", stops: [])
      end
    end

    test "rejects non-list stops" do
      assert_raise Color.PaletteError, ~r/invalid_stops/, fn ->
        Tonal.new("#3b82f6", stops: 50)
      end
    end

    test "rejects duplicate stops" do
      assert_raise Color.PaletteError, ~r/duplicate_stops/, fn ->
        Tonal.new("#3b82f6", stops: [1, 2, 2, 3])
      end
    end

    test "rejects out-of-range light_anchor" do
      assert_raise Color.PaletteError, ~r/invalid_anchor/, fn ->
        Tonal.new("#3b82f6", light_anchor: 1.5)
      end
    end

    test "rejects out-of-range dark_anchor" do
      assert_raise Color.PaletteError, ~r/invalid_anchor/, fn ->
        Tonal.new("#3b82f6", dark_anchor: -0.1)
      end
    end

    test "rejects light_anchor <= dark_anchor" do
      assert_raise Color.PaletteError, ~r/invalid_anchor/, fn ->
        Tonal.new("#3b82f6", light_anchor: 0.3, dark_anchor: 0.5)
      end
    end
  end

  describe "Color.Palette.tonal/2 façade" do
    test "delegates to Tonal.new/2" do
      via_facade = Palette.tonal("#3b82f6", name: "x")
      direct = Tonal.new("#3b82f6", name: "x")

      assert via_facade.stops == direct.stops
      assert via_facade.name == "x"
    end
  end

  describe "Theme.new/2" do
    test "produces all five sub-palettes" do
      theme = Theme.new("#3b82f6")

      for key <- [:primary, :secondary, :tertiary, :neutral, :neutral_variant] do
        assert %Tonal{} = Map.fetch!(theme, key), "expected Tonal struct at :#{key}"
      end
    end

    test "secondary has lower chroma than primary" do
      theme = Theme.new("#3b82f6")

      {:ok, primary_mid} = Color.convert(Map.fetch!(theme.primary.stops, 40), Color.Oklch)
      {:ok, secondary_mid} = Color.convert(Map.fetch!(theme.secondary.stops, 40), Color.Oklch)

      assert secondary_mid.c < primary_mid.c
    end

    test "tertiary has a rotated hue compared to primary" do
      theme = Theme.new("#3b82f6", tertiary_hue_rotation: 60.0)

      {:ok, primary_mid} = Color.convert(Map.fetch!(theme.primary.stops, 40), Color.Oklch)
      {:ok, tertiary_mid} = Color.convert(Map.fetch!(theme.tertiary.stops, 40), Color.Oklch)

      # Hues should differ meaningfully (within a few degrees of 60°).
      diff = abs(tertiary_mid.h - primary_mid.h)

      diff =
        if diff > 180 do
          360 - diff
        else
          diff
        end

      assert_in_delta diff, 60.0, 10.0
    end

    test "neutral has very low chroma" do
      theme = Theme.new("#3b82f6")

      for {_stop, color} <- theme.neutral.stops do
        {:ok, oklch} = Color.convert(color, Color.Oklch)
        assert oklch.c < 0.05, "neutral stop chroma too high: #{oklch.c}"
      end
    end

    test "neutral_variant chroma is higher than neutral" do
      theme = Theme.new("#3b82f6")

      {:ok, n} = Color.convert(Map.fetch!(theme.neutral.stops, 40), Color.Oklch)
      {:ok, nv} = Color.convert(Map.fetch!(theme.neutral_variant.stops, 40), Color.Oklch)

      assert nv.c > n.c
    end

    test "default stops are Material's 0..100" do
      theme = Theme.new("#3b82f6")

      expected = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95, 99, 100]
      assert Enum.sort(Map.keys(theme.primary.stops)) == expected
    end

    test "stores name and seed" do
      theme = Theme.new("#3b82f6", name: "brand")
      assert theme.name == "brand"
      assert %Color.SRGB{} = theme.seed
    end

    test "rejects unknown options" do
      assert_raise Color.PaletteError, ~r/unknown_option/, fn ->
        Theme.new("#3b82f6", nope: true)
      end
    end
  end

  describe "Theme.role/3" do
    test "returns a colour for every light role" do
      theme = Theme.new("#3b82f6")

      for role <- Theme.roles() do
        assert {:ok, %Color.SRGB{}} = Theme.role(theme, role)
      end
    end

    test "returns a colour for every dark role" do
      theme = Theme.new("#3b82f6")

      for role <- Theme.roles() do
        assert {:ok, %Color.SRGB{}} = Theme.role(theme, role, scheme: :dark)
      end
    end

    test "light and dark variants of :primary differ" do
      theme = Theme.new("#3b82f6")

      {:ok, light} = Theme.role(theme, :primary, scheme: :light)
      {:ok, dark} = Theme.role(theme, :primary, scheme: :dark)

      refute light == dark
    end

    test ":primary maps to stop 40 in light scheme" do
      theme = Theme.new("#3b82f6")
      {:ok, via_role} = Theme.role(theme, :primary)
      {:ok, direct} = Tonal.fetch(theme.primary, 40)

      assert via_role == direct
    end

    test "unknown role returns :error" do
      theme = Theme.new("#3b82f6")
      assert :error == Theme.role(theme, :fictional)
    end
  end

  describe "Color.Palette.theme/2 façade" do
    test "delegates to Theme.new/2" do
      via_facade = Palette.theme("#3b82f6", name: "x")
      direct = Theme.new("#3b82f6", name: "x")

      assert via_facade.name == direct.name
      assert Map.keys(via_facade.primary.stops) == Map.keys(direct.primary.stops)
    end
  end

  describe "Contrast.new/2 — WCAG" do
    # Every stop has at least its target's contrast, measured on the
    # color and on its hex value, and no more than `overshoot` times it.
    defp assert_targets_reached(palette, overshoot) do
      for stop <- palette.stops do
        refute stop.color == :unreachable, "target #{stop.target} is unreachable"
        hex = Color.to_hex!(stop.color)
        measured = background_contrast(stop.color, palette)

        assert stop.achieved == measured
        assert min(measured, background_contrast(hex, palette)) >= stop.target, hex

        assert measured <= stop.target * overshoot,
               "#{hex} has contrast #{measured} for #{stop.target}"
      end
    end

    defp background_contrast(color, %{metric: :wcag, background: background}) do
      Color.Contrast.wcag_ratio(color, background)
    end

    defp background_contrast(color, %{metric: :apca, background: background}) do
      abs(Color.Contrast.apca(color, background))
    end

    defp contrast_seeds do
      ["#000000", "#ffffff", "#777777"] ++
        for l <- [0.3, 0.55, 0.8], c <- [0.05, 0.15, 0.3], h <- 0..300//60 do
          Color.to_hex!(%Color.Oklch{l: l, c: c, h: h * 1.0})
        end
    end

    test "every stop is on its target or just past it, as a color and in hex" do
      for seed <- contrast_seeds(), background <- ["white", "black", "#f8fafc", "#111827"] do
        palette = Contrast.new(seed, background: background)
        assert_targets_reached(palette, 1.01)
      end
    end

    test "seeds whose contrast jumps at the gamut boundary reach their target" do
      for {seed, target} <- [{"#ff0000", 3.0}, {"#2bd5a8", 4.5}, {"#c73461", 2.0}] do
        assert_targets_reached(Contrast.new(seed, targets: [target]), 1.01)
      end
    end

    test "every stop is on the side of a mid-tone background with more contrast" do
      for seed <- contrast_seeds(),
          {background, darker?} <- [{"#777777", true}, {"#555555", false}] do
        palette = Contrast.new(seed, background: background, targets: [1.25, 1.5, 2.0, 3.0, 4.5])
        assert_targets_reached(palette, 1.01)
        background_luminance = Color.Contrast.relative_luminance(background)

        for stop <- palette.stops do
          assert Color.Contrast.relative_luminance(stop.color) < background_luminance == darker?
        end
      end
    end

    test "a stop in a wider gamut reaches its target as a color and in hex" do
      for seed <- contrast_seeds() do
        assert_targets_reached(Contrast.new(seed, gamut: :P3_D65), 1.08)
      end
    end

    test "a target is unreachable only where black and white fall short of it" do
      for seed <- contrast_seeds() do
        assert [%{color: %Color.SRGB{}}, %{color: :unreachable, achieved: nil}] =
                 Contrast.new(seed, targets: [21, 21.1]).stops

        assert [%{color: %Color.SRGB{}}, %{color: :unreachable, achieved: nil}] =
                 Contrast.new(seed, background: "#777777", targets: [4.6, 4.7]).stops
      end
    end

    test "default targets are the WCAG band" do
      palette = Contrast.new("#3b82f6")
      assert length(palette.stops) == 8
    end

    test "supports a dark background" do
      palette = Contrast.new("#3b82f6", background: "black", targets: [3.0, 4.5, 7.0])

      for stop <- palette.stops do
        assert stop.color != :unreachable
      end
    end

    test "unreachable targets are marked" do
      # Contrast 20:1 against white is impossible for a blue with
      # any significant chroma — pure black only hits 21:1.
      palette = Contrast.new("#3b82f6", targets: [4.5, 21.5])

      [_, impossible] = palette.stops
      assert impossible.color == :unreachable
    end

    test "preserves hue of the seed" do
      {:ok, seed_oklch} = Color.convert("#3b82f6", Color.Oklch)
      palette = Contrast.new("#3b82f6", targets: [4.5])

      [stop] = palette.stops
      {:ok, stop_oklch} = Color.convert(stop.color, Color.Oklch)

      # Hue survives the gamut mapping to within a few degrees.
      diff = abs(seed_oklch.h - stop_oklch.h)

      diff =
        if diff > 180 do
          360 - diff
        else
          diff
        end

      assert diff < 15, "hue drift too large: #{diff}°"
    end

    test "records background and metric on the struct" do
      palette = Contrast.new("#3b82f6", background: "#eeeeee", targets: [4.5])

      assert palette.metric == :wcag
      assert %Color.SRGB{} = palette.background
    end
  end

  describe "Contrast.new/2 — APCA" do
    test "every stop is on its target or just past it, as a color and in hex" do
      for seed <- contrast_seeds(), background <- ["white", "black"] do
        palette = Contrast.new(seed, metric: :apca, background: background)
        assert_targets_reached(palette, 1.02)
      end
    end

    test "default targets are the APCA band" do
      palette = Contrast.new("#3b82f6", metric: :apca)
      assert length(palette.stops) == 6
    end
  end

  describe "Contrast.fetch/2" do
    test "returns the colour for a known target" do
      palette = Contrast.new("#3b82f6", targets: [4.5, 7.0])
      assert {:ok, %Color.SRGB{}} = Contrast.fetch(palette, 4.5)
    end

    test "returns :error for an unknown target" do
      palette = Contrast.new("#3b82f6", targets: [4.5])
      assert :error == Contrast.fetch(palette, 99.0)
    end
  end

  describe "Contrast.new/2 — option validation" do
    test "rejects unknown options" do
      assert_raise Color.PaletteError, ~r/unknown_option/, fn ->
        Contrast.new("#3b82f6", nope: true)
      end
    end

    test "rejects empty targets" do
      assert_raise Color.PaletteError, ~r/empty_targets/, fn ->
        Contrast.new("#3b82f6", targets: [])
      end
    end

    test "rejects non-numeric targets" do
      assert_raise Color.PaletteError, ~r/invalid_targets/, fn ->
        Contrast.new("#3b82f6", targets: [4.5, :bad])
      end
    end

    test "rejects non-list targets" do
      assert_raise Color.PaletteError, ~r/invalid_targets/, fn ->
        Contrast.new("#3b82f6", targets: 4.5)
      end
    end

    test "rejects unknown metric" do
      assert_raise Color.PaletteError, ~r/invalid_metric/, fn ->
        Contrast.new("#3b82f6", metric: :fake)
      end
    end
  end

  describe "Color.Palette.contrast/2 façade" do
    test "delegates to Contrast.new/2" do
      via_facade = Palette.contrast("#3b82f6", targets: [4.5])
      direct = Contrast.new("#3b82f6", targets: [4.5])

      assert via_facade.stops == direct.stops
    end
  end

  describe "Tonal.to_css/2 and to_tailwind/2" do
    test "to_css emits a :root block with one custom property per stop" do
      palette = Tonal.new("#3b82f6", name: "blue")
      css = Tonal.to_css(palette)

      assert String.starts_with?(css, ":root {\n")
      assert String.ends_with?(css, "}\n")
      assert css =~ "--blue-50:"
      assert css =~ "--blue-500:"
      assert css =~ "--blue-950:"
    end

    test "to_css respects :name and :selector overrides" do
      palette = Tonal.new("#3b82f6")
      css = Tonal.to_css(palette, name: "brand", selector: "[data-theme='light']")

      assert String.starts_with?(css, "[data-theme='light'] {\n")
      assert css =~ "--brand-500:"
    end

    test "to_tailwind emits a @theme block with --color-* variables" do
      palette = Tonal.new("#3b82f6", name: "blue")
      tw = Tonal.to_tailwind(palette)

      assert tw =~ "@theme {"
      assert tw =~ "--color-blue-50:"
      assert tw =~ "--color-blue-500:"
      assert tw =~ "--color-blue-950:"
    end
  end

  describe "ContrastScale.to_css/2 and to_tailwind/2" do
    test "to_css output is a :root block" do
      palette = ContrastScale.new("#3b82f6", name: "guaranteed")
      css = ContrastScale.to_css(palette)
      assert css =~ "--guaranteed-500:"
      assert String.starts_with?(css, ":root {\n")
    end

    test "to_tailwind output is a @theme block" do
      palette = ContrastScale.new("#3b82f6", name: "guaranteed")
      tw = ContrastScale.to_tailwind(palette)
      assert tw =~ "--color-guaranteed-500:"
    end
  end

  describe "Tonal.to_tokens/2 (DTCG)" do
    test "emits a named group keyed by stop label" do
      palette = Tonal.new("#3b82f6", name: "blue")
      tokens = Tonal.to_tokens(palette)

      assert Map.keys(tokens) == ["blue"]
      blue = tokens["blue"]

      assert Enum.sort(Map.keys(blue)) ==
               ["100", "200", "300", "400", "50", "500", "600", "700", "800", "900", "950"]
    end

    test "every stop is a valid DTCG color token" do
      palette = Tonal.new("#3b82f6", name: "blue")
      tokens = Tonal.to_tokens(palette)

      for {_label, token} <- tokens["blue"] do
        assert token["$type"] == "color"
        assert %{"colorSpace" => _, "components" => _, "hex" => _} = token["$value"]
      end
    end

    test "default emit space is Oklch" do
      palette = Tonal.new("#3b82f6", name: "blue")
      tokens = Tonal.to_tokens(palette)

      assert tokens["blue"]["500"]["$value"]["colorSpace"] == "oklch"
    end

    test "alternative space via :space option" do
      palette = Tonal.new("#3b82f6", name: "blue")
      tokens = Tonal.to_tokens(palette, space: Color.SRGB)

      assert tokens["blue"]["500"]["$value"]["colorSpace"] == "srgb"
    end

    test "falls back to \"color\" when palette has no name" do
      palette = Tonal.new("#3b82f6")
      tokens = Tonal.to_tokens(palette)

      assert Map.keys(tokens) == ["color"]
    end
  end

  describe "Theme.to_tokens/2 (DTCG)" do
    test "has palette + role groups" do
      theme = Theme.new("#3b82f6")
      tokens = Theme.to_tokens(theme)

      assert Map.has_key?(tokens, "palette")
      assert Map.has_key?(tokens, "role")
    end

    test "palette group has all five sub-palettes" do
      theme = Theme.new("#3b82f6")
      tokens = Theme.to_tokens(theme)

      for key <- ["primary", "secondary", "tertiary", "neutral", "neutral_variant"] do
        assert Map.has_key?(tokens["palette"], key)
      end
    end

    test "role tokens are DTCG aliases pointing into palette" do
      theme = Theme.new("#3b82f6")
      tokens = Theme.to_tokens(theme)

      primary = tokens["role"]["primary"]
      assert primary["$type"] == "color"
      assert primary["$value"] == "{palette.primary.40}"

      on_primary = tokens["role"]["on_primary"]
      assert on_primary["$value"] == "{palette.primary.100}"
    end

    test "dark scheme uses different role tones" do
      theme = Theme.new("#3b82f6")
      light = Theme.to_tokens(theme, scheme: :light)
      dark = Theme.to_tokens(theme, scheme: :dark)

      assert light["role"]["primary"]["$value"] == "{palette.primary.40}"
      assert dark["role"]["primary"]["$value"] == "{palette.primary.80}"
    end
  end

  describe "ContrastScale.new/2" do
    test "produces the default Tailwind stop set" do
      palette = ContrastScale.new("#3b82f6")

      assert Enum.sort(Map.keys(palette.stops)) ==
               [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]
    end

    test "stores seed, seed_stop, and background" do
      palette = ContrastScale.new("#3b82f6")

      assert %Color.SRGB{} = palette.seed
      assert palette.seed_stop in Map.keys(palette.stops)
      assert %Color.SRGB{} = palette.background
    end

    test "default guarantee is {4.5, 500}" do
      palette = ContrastScale.new("#3b82f6")
      assert palette.guarantee == {4.5, 500}
    end

    # Every two stops at least `apart` labels apart have the contrast
    # the palette says it holds, as colors and as the hex they are
    # written as, with no tolerance.
    defp assert_guarantee_holds(palette) do
      {ratio, apart} = palette.guarantee

      for {a, color_a} <- palette.stops, {b, color_b} <- palette.stops, b - a >= apart do
        exact = pair_contrast(color_a, color_b, palette.metric)
        hex = pair_contrast(Color.to_hex!(color_a), Color.to_hex!(color_b), palette.metric)

        assert min(exact, hex) >= ratio,
               "#{Color.to_hex!(palette.seed)}: stops #{a} and #{b} have contrast " <>
                 "#{exact} (#{hex} as hex), not #{ratio}"
      end

      assert palette.stops[palette.seed_stop] == palette.seed
      palette
    end

    defp pair_contrast(a, b, :wcag) do
      Color.Contrast.wcag_ratio(a, b)
    end

    defp pair_contrast(a, b, :apca) do
      min(abs(Color.Contrast.apca(a, b)), abs(Color.Contrast.apca(b, a)))
    end

    # The seeds the review reported, black, white and their neighbors,
    # and a spread of hue, lightness and chroma.
    defp scale_seeds do
      named = ~w(#14b8a6 #06b6d4 #22c55e #3b82f6 #ff0000 #ffff00 #0000ff
                 #000000 #010101 #777777 #fefefe #ffffff)

      spread =
        for h <- 0..330//30, {l, c} <- [{0.15, 0.1}, {0.4, 0.2}, {0.6, 0.05}, {0.75, 0.3}] do
          Color.to_hex!(%Color.Oklch{l: l, c: c, h: h * 1.0})
        end

      named ++ spread
    end

    test "every two stops 500 apart have a contrast of 4.5, for every seed and background" do
      for seed <- scale_seeds(),
          background <- ["white", "black", "#f8fafc", "#111827", "#777777"] do
        palette = assert_guarantee_holds(ContrastScale.new(seed, background: background))
        assert palette.guarantee == {4.5, 500}
      end
    end

    test "the guarantee holds with hue drift, a wide gamut, APCA and other guarantees" do
      for seed <- scale_seeds(),
          options <- [
            [hue_drift: true],
            [gamut: :P3_D65],
            [metric: :apca, guarantee: {60.0, 500}],
            [metric: :apca, guarantee: {60.0, 500}, background: "black"],
            [guarantee: {7.0, 500}],
            [guarantee: {3.0, 400}],
            [guarantee: {4.5, 600}, background: "black"],
            [guarantee: {4.5, 5}, stops: Enum.to_list(0..9)]
          ] do
        palette = assert_guarantee_holds(ContrastScale.new(seed, options))
        assert palette.guarantee == Keyword.get(options, :guarantee, {4.5, 500})
      end
    end

    test "a stop the gamut puts beyond the next one still keeps the guarantee" do
      # With hue drift on these backgrounds, stop 300 is further from the
      # background than stop 400, and stop 900 has to clear both.
      for {seed, background} <- [{"#4dd906", "#8d3c54"}, {"#1f83df", "#48499f"}] do
        options = [background: background, hue_drift: true]
        palette = assert_guarantee_holds(ContrastScale.new(seed, options))
        assert palette.guarantee == {4.5, 500}
      end
    end

    test "a guarantee no scale can hold is lowered to the ratio the stops have" do
      for seed <- scale_seeds(), guarantee <- [{7.0, 400}, {25, 500}, {1.0e300, 500}] do
        palette = assert_guarantee_holds(ContrastScale.new(seed, guarantee: guarantee))
        assert elem(palette.guarantee, 0) < elem(guarantee, 0)
        assert palette.options[:guarantee] == guarantee
      end
    end

    test "a seed whose own contrast rules a guarantee out lowers it" do
      # 3:1 twice over is 9:1 of the 21:1 there is, so the seed needs a
      # stop with room on both sides. Orange has none, blue does.
      blue = assert_guarantee_holds(ContrastScale.new("#3b82f6", guarantee: {3.0, 300}))
      orange = assert_guarantee_holds(ContrastScale.new("#ff7400", guarantee: {3.0, 300}))

      assert blue.guarantee == {3.0, 300}
      assert {ratio, 300} = orange.guarantee
      assert ratio > 2.7 and ratio < 3.0
    end

    test "a stop whose target is out of reach is as dark or light as a color can be" do
      dark = ContrastScale.new("#3b82f6", guarantee: {3.0, 300})
      light = ContrastScale.new("#3b82f6", guarantee: {3.0, 300}, background: "black")

      assert dark.achieved[950] > 20.5
      assert light.achieved[950] > 20.5
    end

    test "each stop is at least as far from the background as the one before it" do
      for seed <- scale_seeds(), {background, sign} <- [{"white", -1}, {"black", 1}] do
        palette = ContrastScale.new(seed, background: background)

        luminances =
          for label <- ContrastScale.labels(palette) do
            sign * Color.Contrast.relative_luminance(palette.stops[label])
          end

        assert luminances == Enum.sort(luminances), seed
      end
    end

    test "preserves seed exactly at seed_stop" do
      {:ok, seed} = Color.new("#3b82f6")
      palette = ContrastScale.new(seed)

      assert Map.fetch!(palette.stops, palette.seed_stop) == seed
    end

    test "records achieved contrast per stop" do
      palette = ContrastScale.new("#3b82f6")

      for {_label, achieved} <- palette.achieved do
        assert is_number(achieved) and achieved >= 1.0
      end
    end

    test "APCA metric" do
      palette = ContrastScale.new("#3b82f6", metric: :apca, guarantee: {60.0, 500})
      assert palette.metric == :apca
    end

    test "hue drift produces a slightly different scale" do
      flat = ContrastScale.new("#3b82f6", hue_drift: false)
      drifted = ContrastScale.new("#3b82f6", hue_drift: true)

      refute Map.fetch!(flat.stops, 50) == Map.fetch!(drifted.stops, 50)
    end
  end

  describe "ContrastScale validation" do
    test "rejects unknown options" do
      assert_raise Color.PaletteError, ~r/unknown_option/, fn ->
        ContrastScale.new("#3b82f6", nope: true)
      end
    end

    test "rejects non-numeric stops" do
      assert_raise Color.PaletteError, ~r/invalid_stops/, fn ->
        ContrastScale.new("#3b82f6", stops: [:a, :b, :c])
      end
    end

    test "rejects duplicate stops" do
      assert_raise Color.PaletteError, ~r/duplicate_stops/, fn ->
        ContrastScale.new("#3b82f6", stops: [1, 2, 2, 3])
      end
    end

    test "rejects invalid guarantee shape" do
      assert_raise Color.PaletteError, ~r/invalid_guarantee/, fn ->
        ContrastScale.new("#3b82f6", guarantee: {0.5, 100})
      end

      assert_raise Color.PaletteError, ~r/invalid_guarantee/, fn ->
        ContrastScale.new("#3b82f6", guarantee: :nope)
      end
    end

    test "rejects bad metric" do
      assert_raise Color.PaletteError, ~r/invalid_metric/, fn ->
        ContrastScale.new("#3b82f6", metric: :fake)
      end
    end
  end

  describe "ContrastScale.fetch/2 and labels/1" do
    test "fetch returns the colour for a known label" do
      palette = ContrastScale.new("#3b82f6")
      assert {:ok, %Color.SRGB{}} = ContrastScale.fetch(palette, 500)
    end

    test "fetch returns :error for unknown labels" do
      palette = ContrastScale.new("#3b82f6")
      assert :error = ContrastScale.fetch(palette, :missing)
    end

    test "labels/1 preserves order" do
      palette = ContrastScale.new("#3b82f6", stops: [10, 20, 30])
      assert ContrastScale.labels(palette) == [10, 20, 30]
    end
  end

  describe "ContrastScale.to_tokens/2 (DTCG)" do
    test "emits a DTCG token group" do
      palette = ContrastScale.new("#3b82f6", name: "blue")
      tokens = ContrastScale.to_tokens(palette)

      assert Map.keys(tokens) == ["blue"]
      assert tokens["blue"]["500"]["$type"] == "color"
    end

    test "records achieved contrast in $extensions" do
      palette = ContrastScale.new("#3b82f6")
      tokens = ContrastScale.to_tokens(palette)

      ext = tokens["contrast_scale"]["500"]["$extensions"]["color"]
      assert is_number(ext["achieved"])
      assert ext["metric"] == "wcag"
    end

    test "default emit space is Oklch" do
      palette = ContrastScale.new("#3b82f6")
      tokens = ContrastScale.to_tokens(palette)

      assert tokens["contrast_scale"]["500"]["$value"]["colorSpace"] == "oklch"
    end
  end

  describe "semantic/3" do
    test "each hue category lands in the expected Oklch hue range" do
      expected = %{
        red: {0.0, 45.0},
        orange: {40.0, 75.0},
        yellow: {80.0, 115.0},
        green: {125.0, 165.0},
        teal: {170.0, 215.0},
        blue: {230.0, 275.0},
        purple: {285.0, 325.0},
        pink: {325.0, 360.0}
      }

      for {category, {lo, hi}} <- expected do
        color = Palette.semantic("#3b82f6", category)
        {:ok, oklch} = Color.convert(color, Color.Oklch)

        assert oklch.h >= lo and oklch.h <= hi,
               "category #{inspect(category)} hue #{oklch.h} outside [#{lo}, #{hi}]"
      end
    end

    test "semantic aliases resolve to the right hue" do
      {:ok, danger} = Color.convert(Palette.semantic("#3b82f6", :danger), Color.Oklch)
      {:ok, red} = Color.convert(Palette.semantic("#3b82f6", :red), Color.Oklch)
      assert_in_delta danger.h, red.h, 1.0e-3

      {:ok, success} = Color.convert(Palette.semantic("#3b82f6", :success), Color.Oklch)
      {:ok, green} = Color.convert(Palette.semantic("#3b82f6", :green), Color.Oklch)
      assert_in_delta success.h, green.h, 1.0e-3

      {:ok, warning} = Color.convert(Palette.semantic("#3b82f6", :warning), Color.Oklch)
      {:ok, orange} = Color.convert(Palette.semantic("#3b82f6", :orange), Color.Oklch)
      assert_in_delta warning.h, orange.h, 1.0e-3

      {:ok, info} = Color.convert(Palette.semantic("#3b82f6", :info), Color.Oklch)
      {:ok, blue} = Color.convert(Palette.semantic("#3b82f6", :blue), Color.Oklch)
      assert_in_delta info.h, blue.h, 1.0e-3
    end

    test "preserves seed's lightness and chroma" do
      seed = "#3b82f6"
      {:ok, seed_oklch} = Color.convert(seed, Color.Oklch)

      color = Palette.semantic(seed, :red)
      {:ok, oklch} = Color.convert(color, Color.Oklch)

      # Lightness is preserved exactly; chroma may be gamut-clipped
      # but should be close to the seed's (within 0.05).
      assert_in_delta oklch.l, seed_oklch.l, 0.02
      assert_in_delta oklch.c, seed_oklch.c, 0.08
    end

    test ":neutral strips chroma but preserves hue and lightness" do
      seed = "#3b82f6"
      {:ok, seed_oklch} = Color.convert(seed, Color.Oklch)

      color = Palette.semantic(seed, :neutral)
      {:ok, oklch} = Color.convert(color, Color.Oklch)

      assert oklch.c < 0.05
      assert_in_delta oklch.l, seed_oklch.l, 0.02
      assert_in_delta oklch.h, seed_oklch.h, 5.0
    end

    test ":chroma_factor option mutes or amplifies" do
      default = Palette.semantic("#3b82f6", :green)
      muted = Palette.semantic("#3b82f6", :green, chroma_factor: 0.5)
      flat = Palette.semantic("#3b82f6", :green, chroma_factor: 0.0)

      {:ok, default_oklch} = Color.convert(default, Color.Oklch)
      {:ok, muted_oklch} = Color.convert(muted, Color.Oklch)
      {:ok, flat_oklch} = Color.convert(flat, Color.Oklch)

      assert muted_oklch.c < default_oklch.c
      assert flat_oklch.c < muted_oklch.c
      assert flat_oklch.c < 0.02
    end

    test ":lightness option overrides seed's L" do
      dark = Palette.semantic("#3b82f6", :green, lightness: 0.3)
      light = Palette.semantic("#3b82f6", :green, lightness: 0.8)

      {:ok, dark_oklch} = Color.convert(dark, Color.Oklch)
      {:ok, light_oklch} = Color.convert(light, Color.Oklch)

      assert dark_oklch.l < light_oklch.l
      assert_in_delta dark_oklch.l, 0.3, 0.05
      assert_in_delta light_oklch.l, 0.8, 0.05
    end

    test "result is always in the target gamut" do
      for category <- [:red, :green, :blue, :success, :danger, :warning, :info, :neutral] do
        color = Palette.semantic("#3b82f6", category)

        assert Color.Gamut.in_gamut?(color, :SRGB),
               "category #{inspect(category)} produced out-of-gamut colour"
      end
    end

    test "works with any seed input Color.new/1 accepts" do
      red_from_hex = Palette.semantic("#3b82f6", :red)
      red_from_named = Palette.semantic("rebeccapurple", :red)
      {:ok, srgb} = Color.new("#3b82f6")
      red_from_struct = Palette.semantic(srgb, :red)

      for c <- [red_from_hex, red_from_named, red_from_struct] do
        {:ok, oklch} = Color.convert(c, Color.Oklch)
        assert oklch.h >= 0.0 and oklch.h <= 45.0
      end
    end

    test "composes cleanly into a Tonal palette" do
      # The canonical workflow: semantic/3 to get a seed, then tonal/2
      # to generate the full scale for that semantic role.
      danger_seed = Palette.semantic("#3b82f6", :danger)
      danger_scale = Palette.tonal(danger_seed, name: "danger")

      assert danger_scale.name == "danger"
      assert Enum.count(Map.keys(danger_scale.stops)) == 11
      assert Palette.in_gamut?(danger_scale, :SRGB)
    end

    test "unknown category raises" do
      assert_raise Color.PaletteError, ~r/:invalid_category/, fn ->
        Palette.semantic("#3b82f6", :fictional)
      end
    end
  end

  describe "semantic_categories/0" do
    test "lists all supported categories" do
      cats = Palette.semantic_categories()

      for c <- [:red, :orange, :yellow, :green, :teal, :blue, :purple, :pink] do
        assert c in cats
      end

      for c <- [:success, :danger, :error, :destructive, :warning, :info, :neutral] do
        assert c in cats
      end
    end

    test "returned list is sorted and unique" do
      cats = Palette.semantic_categories()
      assert cats == Enum.sort(cats)
      assert cats == Enum.uniq(cats)
    end
  end

  describe "in_gamut? / gamut_report" do
    test "Tonal palette generated against sRGB is fully inside sRGB" do
      palette = Tonal.new("#3b82f6")
      assert Tonal.in_gamut?(palette, :SRGB) == true

      report = Tonal.gamut_report(palette, :SRGB)
      assert report.in_gamut? == true
      assert [] = report.out_of_gamut
      assert length(report.stops) == 11
      assert Enum.all?(report.stops, & &1.in_gamut?)
    end

    test "ContrastScale palette is fully inside sRGB" do
      palette = ContrastScale.new("#3b82f6")
      assert ContrastScale.in_gamut?(palette, :SRGB)
      assert %{in_gamut?: true, out_of_gamut: []} = ContrastScale.gamut_report(palette, :SRGB)
    end

    test "Contrast palette ignores unreachable stops" do
      palette = Contrast.new("#3b82f6", targets: [4.5, 21.5])
      # 21.5 is unreachable for a saturated blue, but in_gamut? should still be true
      # because reachable stops are fine and unreachable stops have no colour to check.
      assert Contrast.in_gamut?(palette, :SRGB)

      report = Contrast.gamut_report(palette, :SRGB)
      assert report.in_gamut? == true

      # Both stops in the report; the unreachable one is marked.
      assert length(report.stops) == 2
      assert Enum.any?(report.stops, &(&1.color == :unreachable))
    end

    test "Theme reports per-sub-palette" do
      theme = Theme.new("#3b82f6")
      assert Theme.in_gamut?(theme, :SRGB)

      report = Theme.gamut_report(theme, :SRGB)
      assert report.in_gamut? == true

      assert Enum.sort(Map.keys(report.sub_palettes)) ==
               [:neutral, :neutral_variant, :primary, :secondary, :tertiary]

      assert Enum.all?(report.sub_palettes, fn {_, r} -> r.in_gamut? end)
    end

    test "Color.Palette.in_gamut?/2 dispatches by struct type" do
      assert Palette.in_gamut?(Tonal.new("#3b82f6"))
      assert Palette.in_gamut?(Theme.new("#3b82f6"))
      assert Palette.in_gamut?(Contrast.new("#3b82f6", targets: [4.5]))
      assert Palette.in_gamut?(ContrastScale.new("#3b82f6"))
    end

    test "Color.Palette.gamut_report/2 dispatches by struct type" do
      assert %{in_gamut?: true} = Palette.gamut_report(Tonal.new("#3b82f6"))
      assert %{in_gamut?: true} = Palette.gamut_report(Theme.new("#3b82f6"))
      assert %{in_gamut?: true} = Palette.gamut_report(Contrast.new("#3b82f6", targets: [4.5]))
      assert %{in_gamut?: true} = Palette.gamut_report(ContrastScale.new("#3b82f6"))
    end

    test "manually-constructed out-of-gamut palette is detected" do
      # Build a Tonal then mutate one stop to a guaranteed out-of-sRGB
      # colour: Display P3 red — its (1, 0, 0) maps outside sRGB.
      palette = Tonal.new("#3b82f6", name: "blue")
      out = %Color.RGB{r: 1.0, g: 0.0, b: 0.0, working_space: :P3_D65}
      bad = %{palette | stops: Map.put(palette.stops, 500, out)}

      refute Tonal.in_gamut?(bad, :SRGB)

      report = Tonal.gamut_report(bad, :SRGB)
      assert report.in_gamut? == false
      assert length(report.out_of_gamut) == 1
      assert hd(report.out_of_gamut).label == 500
    end
  end

  describe "Color.Palette.contrast_scale/2 façade" do
    test "delegates to ContrastScale.new/2" do
      via = Palette.contrast_scale("#3b82f6", name: "x")
      direct = ContrastScale.new("#3b82f6", name: "x")

      assert via.stops == direct.stops
      assert via.name == "x"
    end
  end

  describe "Contrast.to_tokens/2 (DTCG)" do
    test "emits one token per target" do
      palette = Contrast.new("#3b82f6", targets: [3.0, 4.5, 7.0])
      tokens = Contrast.to_tokens(palette)

      assert Enum.sort(Map.keys(tokens["contrast"])) == ["3", "4.5", "7"]
    end

    test "reachable stops have $value with colorSpace" do
      palette = Contrast.new("#3b82f6", targets: [4.5])
      tokens = Contrast.to_tokens(palette)

      t = tokens["contrast"]["4.5"]
      assert t["$type"] == "color"
      assert t["$value"]["colorSpace"] == "oklch"
    end

    test "reachable stops carry the achieved ratio in $extensions" do
      palette = Contrast.new("#3b82f6", targets: [4.5])
      tokens = Contrast.to_tokens(palette)

      ext = tokens["contrast"]["4.5"]["$extensions"]["color"]
      assert_in_delta ext["achieved"], 4.5, 0.1
      assert ext["metric"] == "wcag"
    end

    test "unreachable stops emit a null $value with a reason" do
      # 21:1 is unreachable for a saturated blue against white
      palette = Contrast.new("#3b82f6", targets: [4.5, 21.5])
      tokens = Contrast.to_tokens(palette)

      impossible = tokens["contrast"]["21.5"]
      assert is_nil(impossible["$value"])
      assert impossible["$extensions"]["color"]["reason"] == "unreachable"
    end
  end

  describe "Sort.strategies/0" do
    test "every strategy it returns is accepted by sort/2" do
      for strategy <- Sort.strategies() do
        assert [%Color.SRGB{}] = Sort.sort(["#ff0000"], strategy: strategy)
      end
    end

    test "sort/2 rejects a strategy it does not return" do
      refute :bogus in Sort.strategies()

      assert_raise Color.PaletteError, fn ->
        Sort.sort(["#ff0000"], strategy: :bogus)
      end
    end
  end

  describe "Sort.sort/2 — :hue_lightness" do
    test "primary colours land in rainbow order" do
      hexes = ["#0000ff", "#ff0000", "#00ff00", "#ffff00"]

      result =
        hexes
        |> Sort.sort()
        |> Enum.map(&Color.to_hex!/1)

      assert result == ["#ff0000", "#ffff00", "#00ff00", "#0000ff"]
    end

    test "grays bucket to the front by default, sorted dark to light" do
      hexes = ["#ff0000", "#ffffff", "#000000", "#808080", "#00ff00"]

      result =
        hexes
        |> Sort.sort()
        |> Enum.map(&Color.to_hex!/1)

      # Grays first (dark→light), then chromatic rainbow.
      assert result == ["#000000", "#808080", "#ffffff", "#ff0000", "#00ff00"]
    end

    test ":grays :after places achromatic colours at the end" do
      hexes = ["#808080", "#ff0000", "#00ff00"]

      result =
        Sort.sort(hexes, grays: :after)
        |> Enum.map(&Color.to_hex!/1)

      assert result == ["#ff0000", "#00ff00", "#808080"]
    end

    test ":grays :exclude drops achromatic colours entirely" do
      hexes = ["#808080", "#ff0000", "#000000", "#00ff00"]

      result =
        Sort.sort(hexes, grays: :exclude)
        |> Enum.map(&Color.to_hex!/1)

      assert result == ["#ff0000", "#00ff00"]
    end

    test "default :hue_origin (15°) wraps sub-15° hues past pure red to the end" do
      # A colour at Oklch H = 5° sits *below* the 15° cut, so
      # under the default origin its normalised hue is 350° and
      # it lands at the very end of the strip — after pure red
      # (≈29°) and after blue (≈264°). Setting origin=0° puts
      # H=5° before pure red, demonstrating the cut is what
      # moves between the two configurations.
      below_cut = %Color.Oklch{l: 0.55, c: 0.18, h: 5.0, alpha: nil}
      {:ok, below_cut_srgb} = Color.Gamut.to_gamut(below_cut, :SRGB)

      {:ok, red} = Color.new("#ff0000")
      {:ok, blue} = Color.new("#0000ff")

      assert Sort.sort([below_cut_srgb, red, blue]) == [red, blue, below_cut_srgb]

      assert Sort.sort([below_cut_srgb, red, blue], hue_origin: 0.0) ==
               [below_cut_srgb, red, blue]
    end

    test ":hue_origin rotates the cut point in the hue circle" do
      hexes = ["#ff0000", "#00ff00", "#0000ff"]

      # With origin at 180° (roughly cyan), the rainbow starts
      # after cyan, meaning blue comes first, then red wraps
      # around, then green.
      result =
        Sort.sort(hexes, hue_origin: 180.0)
        |> Enum.map(&Color.to_hex!/1)

      assert result == ["#0000ff", "#ff0000", "#00ff00"]
    end

    test "within a single hue, darker lightnesses come first" do
      # Two shades of blue, hue essentially the same.
      hexes = ["#7fa5ff", "#0000ff"]

      result =
        Sort.sort(hexes)
        |> Enum.map(&Color.to_hex!/1)

      # Darker blue first, lighter second.
      assert result == ["#0000ff", "#7fa5ff"]
    end

    test "preserves input structs (SRGB in, SRGB out)" do
      {:ok, red} = Color.new("#ff0000")
      {:ok, blue} = Color.new("#0000ff")

      assert [%Color.SRGB{}, %Color.SRGB{}] = Sort.sort([red, blue])
    end

    test "handles an empty list" do
      assert [] = Sort.sort([])
    end

    test "handles a single colour" do
      hexes = ["#3b82f6"]
      assert [%Color.SRGB{}] = Sort.sort(hexes)
    end
  end

  describe "Sort.sort/2 — :stepped_hue" do
    test "produces bucketed rainbow with zig-zag lightness" do
      # Two shades in the red bucket, two in the green bucket.
      # Pin `buckets: 4` so red lands in bucket 0 (0–90°, even, dark→light)
      # and green lands in bucket 1 (90–180°, odd, light→dark) regardless
      # of where the default `hue_origin` cuts the wheel.
      hexes = ["#400000", "#ff8080", "#004000", "#80ff80"]

      result =
        Sort.sort(hexes, strategy: :stepped_hue, buckets: 4)
        |> Enum.map(&Color.to_hex!/1)

      assert result == ["#400000", "#ff8080", "#80ff80", "#004000"]
    end

    test "rejects buckets < 2" do
      assert_raise Color.PaletteError, ~r/:buckets/, fn ->
        Sort.sort(["#ff0000"], strategy: :stepped_hue, buckets: 1)
      end
    end
  end

  describe "Sort.sort/2 — :lightness" do
    test "sorts dark to light regardless of hue" do
      hexes = ["#ffffff", "#ff0000", "#000000", "#00ff00"]

      result =
        Sort.sort(hexes, strategy: :lightness)
        |> Enum.map(&Color.to_hex!/1)

      # black, red, green, white (ordered by Oklch L).
      assert result == ["#000000", "#ff0000", "#00ff00", "#ffffff"]
    end
  end

  describe "Sort.sort/2 — validation" do
    test "rejects unknown options" do
      assert_raise Color.PaletteError, ~r/unknown/, fn ->
        Sort.sort(["#ff0000"], bogus: true)
      end
    end

    test "rejects unknown strategy" do
      assert_raise Color.PaletteError, ~r/strategy/, fn ->
        Sort.sort(["#ff0000"], strategy: :rainbow)
      end
    end

    test "rejects hue_origin outside [0, 360)" do
      assert_raise Color.PaletteError, ~r/hue_origin/, fn ->
        Sort.sort(["#ff0000"], hue_origin: 360.0)
      end
    end

    test "rejects negative chroma_threshold" do
      assert_raise Color.PaletteError, ~r/chroma_threshold/, fn ->
        Sort.sort(["#ff0000"], chroma_threshold: -0.1)
      end
    end

    test "rejects invalid :grays value" do
      assert_raise Color.PaletteError, ~r/grays/, fn ->
        Sort.sort(["#ff0000"], grays: :middle)
      end
    end
  end

  describe "Palette.sort/2 wrapper" do
    test "delegates to Sort.sort/2" do
      hexes = ["#0000ff", "#ff0000"]
      assert Palette.sort(hexes) == Sort.sort(hexes)
    end
  end

  describe "Summarize.summarize/3" do
    alias Color.Palette.Summarize

    test "merges near-duplicates into k clusters" do
      # Three reds and three blues — k=2 should collapse each
      # neighbourhood to one representative.
      reds = ["#ff0000", "#fa0202", "#ee0404"]
      blues = ["#0000ff", "#0202fa", "#0404ee"]
      result = Summarize.summarize(reds ++ blues, 2)

      assert length(result) == 2
      hexes = Enum.map(result, &Color.to_hex!/1)
      # One representative is reddish, the other bluish.
      assert Enum.any?(hexes, &String.starts_with?(&1, "#ff")) or
               Enum.any?(hexes, &String.starts_with?(&1, "#fa")) or
               Enum.any?(hexes, &String.starts_with?(&1, "#ee"))

      assert Enum.any?(hexes, &String.starts_with?(&1, "#00"))
    end

    test "returns input unchanged when length(colors) <= k" do
      hexes = ["#ff0000", "#0000ff"]

      result =
        Summarize.summarize(hexes, 5)
        |> Enum.map(&Color.to_hex!/1)

      assert result == ["#ff0000", "#0000ff"]
    end

    test "chromatic clusters return the highest-chroma member" do
      # A vivid red plus two muted variants. The cluster
      # centroid sits between them, but the representative
      # should be the vivid one because the centroid chroma
      # exceeds the rep_chroma_threshold.
      vivid = "#ff0000"
      muted_a = "#cc4040"
      muted_b = "#dd5555"

      [rep] = Summarize.summarize([muted_a, vivid, muted_b], 1)
      assert Color.to_hex!(rep) == "#ff0000"
    end

    test "achromatic clusters return the closest-to-centroid member" do
      # Dark, mid, light gray. Centroid lightness is ~0.5 (mid),
      # so the rep must be the middle gray rather than either
      # extreme.
      hexes = ["#404040", "#808080", "#c0c0c0"]

      [rep] = Summarize.summarize(hexes, 1)
      assert Color.to_hex!(rep) == "#808080"
    end

    test "weights pull the centroid toward the heavier inputs" do
      # Two blues and one red, with the red weighted heavily.
      # When merging to k=1 the centroid should land near red.
      hexes = ["#0000ff", "#0000ff", "#ff0000"]

      [rep] =
        Summarize.summarize(hexes, 1, weights: [1.0, 1.0, 100.0])

      {:ok, oklch} = Color.convert(rep, Color.Oklch)
      # Pure red is around H ≈ 29° in Oklch; pure blue around 264°.
      # With red dominating, the rep should sit closer to red.
      assert oklch.h < 90 or oklch.h > 270
    end

    test "preserves an exact representative from the input set" do
      # Merging shouldn't synthesise new colours — every output
      # must be one of the input swatches.
      hexes = ["#a0c0e0", "#10203f", "#ff8800", "#ffe000", "#a0a0a0"]
      input_set = MapSet.new(hexes)

      result =
        Summarize.summarize(hexes, 3)
        |> Enum.map(&Color.to_hex!/1)

      assert length(result) == 3
      Enum.each(result, fn hex -> assert hex in input_set end)
    end

    test "rejects mismatched weights length" do
      assert_raise Color.PaletteError, ~r/weights/, fn ->
        Summarize.summarize(["#ff0000", "#00ff00"], 1, weights: [1.0])
      end
    end

    test "rejects negative weights" do
      assert_raise Color.PaletteError, ~r/weights/, fn ->
        Summarize.summarize(["#ff0000", "#00ff00"], 1, weights: [-1.0, 1.0])
      end
    end

    test "rejects non-positive ab_weight" do
      assert_raise Color.PaletteError, ~r/ab_weight/, fn ->
        Summarize.summarize(["#ff0000"], 1, ab_weight: 0)
      end
    end

    test "rejects unknown options" do
      assert_raise Color.PaletteError, ~r/bogus/, fn ->
        Summarize.summarize(["#ff0000"], 1, bogus: :nope)
      end
    end

    test "Palette.summarize/3 delegates to Summarize.summarize/3" do
      hexes = ["#ff0000", "#fa0202", "#0000ff"]
      assert Palette.summarize(hexes, 2) == Summarize.summarize(hexes, 2)
    end
  end

  describe "Cluster.from_colors/2" do
    alias Color.Palette.Cluster

    test "produces one singleton cluster per input" do
      [c1, c2] = Cluster.from_colors(["#ff0000", "#0000ff"])

      assert c1.mass == 1.0
      assert length(c1.members) == 1
      assert Color.to_hex!(hd(c1.members).output) == "#ff0000"

      assert c2.mass == 1.0
      assert Color.to_hex!(hd(c2.members).output) == "#0000ff"
    end

    test "honours explicit weights" do
      [c1, c2] = Cluster.from_colors(["#ff0000", "#0000ff"], weights: [3.0, 0.5])

      assert c1.mass == 3.0
      assert hd(c1.members).mass == 3.0
      assert c2.mass == 0.5
    end

    test "rejects mismatched weights length" do
      assert_raise Color.PaletteError, ~r/weights/, fn ->
        Cluster.from_colors(["#ff0000", "#00ff00"], weights: [1.0])
      end
    end

    test "rejects negative weights" do
      assert_raise Color.PaletteError, ~r/weights/, fn ->
        Cluster.from_colors(["#ff0000"], weights: [-1.0])
      end
    end

    test "carries oklab + oklch through to members for downstream use" do
      [%{members: [m]}] = Cluster.from_colors(["#ff0000"])

      assert %Color.Oklab{} = m.oklab
      assert %Color.Oklch{} = m.oklch
      # Pure red sits at Oklch H ≈ 29° with positive a (red axis).
      assert m.oklab.a > 0
      assert_in_delta m.oklch.h, 29.0, 2.0
    end
  end

  describe "Cluster.merge_until/3" do
    alias Color.Palette.Cluster

    test "is a no-op when the input already meets the target" do
      input = Cluster.from_colors(["#ff0000", "#0000ff"])

      assert Cluster.merge_until(input, 2) == input
      assert Cluster.merge_until(input, 5) == input
    end

    test "collapses N inputs into exactly target_count clusters" do
      input = Cluster.from_colors(["#ff0000", "#fe0202", "#fc0404", "#0000ff", "#0202fc"])
      result = Cluster.merge_until(input, 2)

      assert length(result) == 2
      total_members = Enum.sum(Enum.map(result, &length(&1.members)))
      assert total_members == 5
    end

    test "merged centroid is the mass-weighted mean" do
      input = Cluster.from_colors(["#ff0000", "#0000ff"], weights: [3.0, 1.0])
      [merged] = Cluster.merge_until(input, 1)

      assert merged.mass == 4.0
      [c1, c2] = input
      {l1, a1, b1} = c1.centroid
      {l2, a2, b2} = c2.centroid

      expected = {
        (l1 * 3.0 + l2 * 1.0) / 4.0,
        (a1 * 3.0 + a2 * 1.0) / 4.0,
        (b1 * 3.0 + b2 * 1.0) / 4.0
      }

      {ml, ma, mb} = merged.centroid
      {el, ea, eb} = expected
      assert_in_delta ml, el, 1.0e-9
      assert_in_delta ma, ea, 1.0e-9
      assert_in_delta mb, eb, 1.0e-9
    end

    test "operates on caller-built clusters (image pipeline shape)" do
      # The :image library produces clusters from K-means
      # centroids without going through `from_colors`. Smoke-test
      # that any map matching the documented shape works.
      red_oklab = oklab_for("#ff0000")
      red_oklch = oklch_for("#ff0000")
      blue_oklab = oklab_for("#0000ff")
      blue_oklch = oklch_for("#0000ff")

      clusters = [
        %{
          centroid: {red_oklab.l, red_oklab.a, red_oklab.b},
          mass: 100.0,
          members: [%{output: :red, oklab: red_oklab, oklch: red_oklch, mass: 100.0}]
        },
        %{
          centroid: {blue_oklab.l, blue_oklab.a, blue_oklab.b},
          mass: 50.0,
          members: [%{output: :blue, oklab: blue_oklab, oklch: blue_oklch, mass: 50.0}]
        }
      ]

      [merged] = Cluster.merge_until(clusters, 1)
      assert merged.mass == 150.0
      assert Enum.sort(Enum.map(merged.members, & &1.output)) == [:blue, :red]
    end

    test "rejects non-positive ab_weight" do
      input = Cluster.from_colors(["#ff0000", "#0000ff"])

      assert_raise Color.PaletteError, ~r/ab_weight/, fn ->
        Cluster.merge_until(input, 1, ab_weight: 0)
      end
    end

    defp oklab_for(hex) do
      {:ok, srgb} = Color.new(hex)
      {:ok, oklab} = Color.convert(srgb, Color.Oklab)
      oklab
    end

    defp oklch_for(hex) do
      {:ok, srgb} = Color.new(hex)
      {:ok, oklch} = Color.convert(srgb, Color.Oklch)
      %{oklch | l: oklch.l || 0.0, c: oklch.c || 0.0, h: oklch.h || 0.0}
    end
  end

  describe "Cluster.representative/2" do
    alias Color.Palette.Cluster

    test "chromatic clusters return the highest mass-weighted-chroma member" do
      [cluster] =
        Cluster.from_colors(["#cc4040", "#ff0000", "#dd5555"])
        |> Cluster.merge_until(1)

      assert Color.to_hex!(Cluster.representative(cluster)) == "#ff0000"
    end

    test "achromatic clusters return the closest-to-centroid member" do
      [cluster] =
        Cluster.from_colors(["#404040", "#808080", "#c0c0c0"])
        |> Cluster.merge_until(1)

      assert Color.to_hex!(Cluster.representative(cluster)) == "#808080"
    end

    test "honours :rep_chroma_threshold by routing borderline-chromatic clusters either way" do
      # A near-grey cluster (centroid chroma ≈ 0.025): with the
      # default threshold (0.03) it falls into the achromatic
      # branch; lowering the threshold below the centroid's
      # chroma forces the chromatic branch.
      [cluster] =
        Cluster.from_colors(["#888080", "#807880"])
        |> Cluster.merge_until(1)

      {_l, a, b} = cluster.centroid
      centroid_chroma = :math.sqrt(a * a + b * b)
      assert centroid_chroma > 0.0 and centroid_chroma < 0.03

      # Default — achromatic branch.
      assert Cluster.representative(cluster) ==
               Cluster.representative(cluster, rep_chroma_threshold: 0.03)

      # Threshold below the centroid's actual chroma — chromatic
      # branch (highest mass-weighted-chroma member).
      forced = Cluster.representative(cluster, rep_chroma_threshold: 0.0)
      assert %Color.SRGB{} = forced
    end
  end

  describe "Cluster.distance/3" do
    alias Color.Palette.Cluster

    test "returns 0 for identical points" do
      assert Cluster.distance({0.5, 0.0, 0.0}, {0.5, 0.0, 0.0}, 2.0) == 0.0
    end

    test "weighting (a, b) higher than L makes hue-mismatch dominate" do
      # Same L, different a → distance scales with √ab_weight.
      d1 = Cluster.distance({0.5, 0.0, 0.0}, {0.5, 0.1, 0.0}, 1.0)
      d4 = Cluster.distance({0.5, 0.0, 0.0}, {0.5, 0.1, 0.0}, 4.0)
      assert_in_delta d4 / d1, 2.0, 1.0e-9
    end
  end

  describe "Color.Material" do
    test "accepts hex inputs and stores normalised SRGB" do
      mat = Material.new("#ff0000", metallic: 1.0, roughness: 0.3)

      assert %Color.SRGB{} = mat.base_color
      assert Color.to_hex!(mat.base_color) == "#ff0000"
      assert mat.metallic == 1.0
      assert mat.roughness == 0.3
    end

    test "accepts CSS named colours" do
      mat = Material.new("saddlebrown")
      assert Color.to_hex!(mat.base_color) == "#8b4513"
    end

    test "accepts a pre-parsed SRGB struct" do
      {:ok, red} = Color.new("#ff0000")
      mat = Material.new(red, name: "red plastic")

      assert mat.base_color == red
      assert mat.name == "red plastic"
    end

    test "applies sensible defaults" do
      mat = Material.new("#888888")

      assert mat.metallic == 0.0
      assert mat.roughness == 0.5
      assert mat.clearcoat == 0.0
      assert mat.clearcoat_roughness == 0.03
      assert is_nil(mat.name)
    end

    test "rejects metallic outside [0, 1]" do
      assert_raise Color.PaletteError, ~r/metallic/, fn ->
        Material.new("#ff0000", metallic: 1.5)
      end
    end

    test "rejects roughness outside [0, 1]" do
      assert_raise Color.PaletteError, ~r/roughness/, fn ->
        Material.new("#ff0000", roughness: -0.1)
      end
    end

    test "rejects unknown options" do
      assert_raise Color.PaletteError, ~r/unknown/, fn ->
        Material.new("#ff0000", bogus: 1)
      end
    end

    test "to_pbr_tuple returns bucket 1 for a pure metal" do
      mat = Material.new("#c0c0c0", metallic: 1.0, roughness: 0.2)
      {bucket, _h, _l, rough} = Material.to_pbr_tuple(mat)

      assert bucket == 1
      assert rough == 0.2
    end

    test "to_pbr_tuple respects a custom metallic_threshold" do
      mat = Material.new("#c0c0c0", metallic: 0.4)
      assert {0, _, _, _} = Material.to_pbr_tuple(mat)
      assert {1, _, _, _} = Material.to_pbr_tuple(mat, metallic_threshold: 0.3)
    end
  end

  describe "Sort.sort/2 — :material_pbr" do
    test "dielectrics come before metals by default" do
      plastic = Material.new("#ff0000", metallic: 0.0, roughness: 0.6, name: "plastic")
      metal = Material.new("#ffd700", metallic: 1.0, roughness: 0.05, name: "metal")

      assert [^plastic, ^metal] =
               Sort.sort([metal, plastic], strategy: :material_pbr)
    end

    test ":metals :before flips bucket order" do
      plastic = Material.new("#ff0000", metallic: 0.0, name: "plastic")
      metal = Material.new("#ffd700", metallic: 1.0, name: "metal")

      assert [^metal, ^plastic] =
               Sort.sort([plastic, metal], strategy: :material_pbr, metals: :before)
    end

    test "within a single bucket, colours sort by hue then lightness" do
      red_plastic = Material.new("#ff0000", name: "red")
      green_plastic = Material.new("#00ff00", name: "green")
      blue_plastic = Material.new("#0000ff", name: "blue")

      names =
        [blue_plastic, red_plastic, green_plastic]
        |> Sort.sort(strategy: :material_pbr)
        |> Enum.map(& &1.name)

      assert names == ["red", "green", "blue"]
    end

    test "gloss tiebreaker: same base colour, glossy first by default" do
      gloss = Material.new("#ff0000", roughness: 0.05, name: "gloss")
      matte = Material.new("#ff0000", roughness: 0.9, name: "matte")

      assert [%Material{name: "gloss"}, %Material{name: "matte"}] =
               Sort.sort([matte, gloss], strategy: :material_pbr)
    end

    test ":roughness_order :matte_first reverses the gloss tiebreaker" do
      gloss = Material.new("#ff0000", roughness: 0.05, name: "gloss")
      matte = Material.new("#ff0000", roughness: 0.9, name: "matte")

      assert [%Material{name: "matte"}, %Material{name: "gloss"}] =
               Sort.sort([gloss, matte],
                 strategy: :material_pbr,
                 roughness_order: :matte_first
               )
    end

    test "metallic_threshold controls bucket assignment" do
      borderline = Material.new("#c0c0c0", metallic: 0.4, name: "semi")
      clear_plastic = Material.new("#ff0000", metallic: 0.0, name: "plastic")

      # Default threshold 0.5 → borderline stays in dielectric bucket.
      # Within dielectrics the gray sub-bucket (semi) comes before
      # the chromatic sub-bucket (plastic) under `:grays :before`.
      assert [%Material{name: "semi"}, %Material{name: "plastic"}] =
               Sort.sort([borderline, clear_plastic], strategy: :material_pbr)

      # Lower threshold to 0.3 → borderline crosses into the metal
      # bucket, which (with `:metals :after`) lands last.
      assert [%Material{name: "plastic"}, %Material{name: "semi"}] =
               Sort.sort([borderline, clear_plastic],
                 strategy: :material_pbr,
                 metallic_threshold: 0.3
               )
    end

    test "mixed plain-colour + material list works" do
      hex = "#0000ff"
      red_mat = Material.new("#ff0000", name: "red mat")
      gold = Material.new("#ffd700", metallic: 1.0, name: "gold")

      sorted = Sort.sort([gold, hex, red_mat], strategy: :material_pbr)

      # Red-material (dielectric) first, blue hex (plain → dielectric)
      # second, gold metal last.
      assert [%Material{name: "red mat"}, %Color.SRGB{} = blue, %Material{name: "gold"}] = sorted

      assert Color.to_hex!(blue) == "#0000ff"
    end

    test "preserves Material structs in output" do
      mat = Material.new("#ff0000", name: "red")

      assert [%Material{name: "red"}] = Sort.sort([mat], strategy: :material_pbr)
    end

    test "rejects metallic_threshold outside (0, 1]" do
      assert_raise Color.PaletteError, ~r/metallic_threshold/, fn ->
        Sort.sort(["#ff0000"], strategy: :material_pbr, metallic_threshold: 0.0)
      end
    end

    test "rejects invalid :metals value" do
      assert_raise Color.PaletteError, ~r/metals/, fn ->
        Sort.sort(["#ff0000"], strategy: :material_pbr, metals: :middle)
      end
    end

    test "rejects invalid :roughness_order" do
      assert_raise Color.PaletteError, ~r/roughness_order/, fn ->
        Sort.sort(["#ff0000"], strategy: :material_pbr, roughness_order: :loudest_first)
      end
    end
  end

  describe "bad input raises Color.PaletteError" do
    @bad "not-a-color"

    defp assert_palette_error(reason, fun) do
      error = assert_raise Color.PaletteError, fun
      assert error.reason == reason
    end

    test "an invalid seed, background or gamut in a constructor" do
      for build <- [
            &Color.Palette.tonal/2,
            &Color.Palette.theme/2,
            &Color.Palette.contrast/2,
            &Color.Palette.contrast_scale/2,
            &Tonal.new/2,
            &Theme.new/2,
            &Contrast.new/2,
            &ContrastScale.new/2
          ] do
        assert_palette_error(:invalid_seed, fn -> build.(@bad, []) end)
        assert_palette_error(:invalid_seed, fn -> build.(nil, []) end)
        assert_palette_error(:invalid_gamut, fn -> build.("red", gamut: :Bogus) end)
      end

      for build <- [&Contrast.new/2, &ContrastScale.new/2] do
        assert_palette_error(:invalid_background, fn -> build.("red", background: @bad) end)
      end
    end

    test "Theme option values" do
      for {option, value} <- [
            neutral_chroma: :x,
            neutral_chroma: -0.1,
            neutral_variant_chroma: nil,
            secondary_chroma_factor: :x,
            secondary_chroma_factor: -1
          ] do
        reason = :"invalid_#{option}"

        assert_palette_error(reason, fn -> Color.Palette.theme("red", [{option, value}]) end)
        assert_palette_error(reason, fn -> Theme.new("red", [{option, value}]) end)
      end

      for value <- [:x, nil, "60"] do
        assert_palette_error(:invalid_tertiary_hue_rotation, fn ->
          Theme.new("red", tertiary_hue_rotation: value)
        end)
      end
    end

    test "Theme accepts zero chroma and any rotation, however large" do
      assert %Theme{} = Theme.new("red", secondary_chroma_factor: 0, neutral_chroma: 0.0)

      hexes = fn theme -> Enum.map(theme.tertiary.stops, fn {_, c} -> Color.to_hex!(c) end) end
      reference = hexes.(Theme.new("#3b82f6", tertiary_hue_rotation: 60))

      for rotation <- [420, -300, 60 + 360 * 1_000_000_000] do
        assert hexes.(Theme.new("#3b82f6", tertiary_hue_rotation: rotation)) == reference
      end
    end

    test "hue_drift must be a boolean" do
      for build <- [&Tonal.new/2, &Theme.new/2, &ContrastScale.new/2],
          value <- [:x, nil, 1, "true"] do
        assert_palette_error(:invalid_option, fn -> build.("red", hue_drift: value) end)
      end
    end

    test "semantic/3" do
      assert_palette_error(:invalid_seed, fn -> Color.Palette.semantic(@bad, :info) end)
      assert_palette_error(:invalid_category, fn -> Color.Palette.semantic("red", :bogus) end)

      for category <- [:info, :neutral] do
        assert_palette_error(:invalid_gamut, fn ->
          Color.Palette.semantic("red", category, gamut: :Bogus)
        end)

        assert_palette_error(:invalid_lightness, fn ->
          Color.Palette.semantic("red", category, lightness: 1.5)
        end)
      end

      assert_palette_error(:invalid_chroma_factor, fn ->
        Color.Palette.semantic("red", :info, chroma_factor: :x)
      end)

      assert_palette_error(:invalid_chroma_factor, fn ->
        Color.Palette.semantic("red", :info, chroma_factor: -1)
      end)
    end

    test "an invalid color in a list" do
      assert_palette_error(:invalid_color, fn -> Color.Palette.sort(["red", @bad]) end)
      assert_palette_error(:invalid_color, fn -> Color.Palette.summarize(["red", @bad], 2) end)
      assert_palette_error(:invalid_color, fn -> Color.Palette.Cluster.from_colors([@bad]) end)
    end

    test "sort and summarize with an argument of the wrong shape" do
      assert_palette_error(:invalid_colors, fn -> Color.Palette.sort(:red) end)
      assert_palette_error(:invalid_colors, fn -> Color.Palette.summarize("red", 2) end)

      for k <- [0, -1, 2.0, nil] do
        assert_palette_error(:invalid_k, fn -> Color.Palette.summarize(["red"], k) end)
      end
    end

    test "an improper list or a non-list of colors" do
      improper = ["red", "blue" | "green"]

      assert_palette_error(:invalid_colors, fn -> Color.Palette.sort(improper) end)
      assert_palette_error(:invalid_colors, fn -> Color.Palette.Sort.sort(improper) end)
      assert_palette_error(:invalid_colors, fn -> Color.Palette.summarize(improper, 2) end)
      assert_palette_error(:invalid_colors, fn -> Color.Palette.Cluster.from_colors(improper) end)
      assert_palette_error(:invalid_colors, fn -> Color.Palette.Cluster.from_colors(:red) end)
    end

    test "an invalid material color" do
      assert_palette_error(:invalid_color, fn -> Color.Material.new(@bad) end)

      material = %Color.Material{base_color: @bad, metallic: 0.0, roughness: 0.5}

      assert_palette_error(:invalid_color, fn -> Color.Material.to_pbr_tuple(material) end)

      metal = Color.Material.new("red", metallic: 0.7)

      for threshold <- [:x, nil, 0, -0.5, 1.5, "0.5"] do
        assert_palette_error(:invalid_metallic_threshold, fn ->
          Color.Material.to_pbr_tuple(metal, metallic_threshold: threshold)
        end)
      end

      assert_palette_error(:unknown_option, fn ->
        Color.Material.to_pbr_tuple(metal, threshold: 0.5)
      end)

      assert {0, _, _, _} = Color.Material.to_pbr_tuple(metal, metallic_threshold: 1.0)

      assert_palette_error(:invalid_color, fn ->
        Sort.sort([material], strategy: :material_pbr)
      end)
    end

    test "an unknown :scheme" do
      theme = Color.Palette.theme("red")

      for scheme <- [:bogus, nil, "dark"] do
        assert_palette_error(:invalid_scheme, fn ->
          Theme.role(theme, :primary, scheme: scheme)
        end)

        assert_palette_error(:invalid_scheme, fn -> Theme.to_tokens(theme, scheme: scheme) end)
      end
    end

    test ":weights that are not a list of numbers" do
      for weights <- [:x, "1", ["a", "b"], [1.0 | 2.0]] do
        assert_palette_error(:invalid_weights, fn ->
          Color.Palette.summarize(["red", "blue"], 2, weights: weights)
        end)

        assert_palette_error(:invalid_weights, fn ->
          Color.Palette.Cluster.from_colors(["red", "blue"], weights: weights)
        end)
      end
    end

    test "an unknown gamut in gamut_report/2 and in_gamut?/2" do
      palettes = [
        Color.Palette.tonal("red"),
        Color.Palette.theme("red"),
        Color.Palette.contrast("red"),
        Color.Palette.contrast_scale("red")
      ]

      for palette <- palettes, gamut <- [:Bogus, nil, "SRGB"] do
        assert_palette_error(:invalid_gamut, fn -> Color.Palette.gamut_report(palette, gamut) end)
        assert_palette_error(:invalid_gamut, fn -> Color.Palette.in_gamut?(palette, gamut) end)
      end

      for palette <- palettes do
        assert is_boolean(Color.Palette.in_gamut?(palette, :P3_D65))
      end
    end

    test "options that are not a keyword list" do
      tonal = Color.Palette.tonal("red")
      theme = Color.Palette.theme("red")
      contrast = Color.Palette.contrast("red")
      scale = Color.Palette.contrast_scale("red")
      cluster = hd(Color.Palette.Cluster.from_colors(["red"]))
      material = Color.Material.new("red")

      calls = [
        &Color.Palette.tonal("red", &1),
        &Color.Palette.theme("red", &1),
        &Color.Palette.contrast("red", &1),
        &Color.Palette.contrast_scale("red", &1),
        &Color.Palette.semantic("red", :info, &1),
        &Color.Palette.sort(["red"], &1),
        &Color.Palette.summarize(["red"], 1, &1),
        &Color.Palette.Cluster.from_colors(["red"], &1),
        &Color.Palette.Cluster.merge_until([cluster], 1, &1),
        &Color.Palette.Cluster.representative(cluster, &1),
        &Color.Material.new("red", &1),
        &Color.Material.to_pbr_tuple(material, &1),
        &Tonal.to_tokens(tonal, &1),
        &Tonal.to_css(tonal, &1),
        &Tonal.to_tailwind(tonal, &1),
        &Theme.role(theme, :primary, &1),
        &Theme.to_tokens(theme, &1),
        &Contrast.to_tokens(contrast, &1),
        &ContrastScale.to_tokens(scale, &1),
        &ContrastScale.to_css(scale, &1),
        &ContrastScale.to_tailwind(scale, &1)
      ]

      for call <- calls, options <- [nil, :x, [:x], [{"space", Color.SRGB}]] do
        assert_palette_error(:invalid_options, fn -> call.(options) end)
      end
    end

    test "an unsupported token :space" do
      palettes = [
        {&Tonal.to_tokens/2, Color.Palette.tonal("red")},
        {&Theme.to_tokens/2, Color.Palette.theme("red")},
        {&Contrast.to_tokens/2, Color.Palette.contrast("red")},
        {&ContrastScale.to_tokens/2, Color.Palette.contrast_scale("red")}
      ]

      for {to_tokens, palette} <- palettes, space <- [:bogus, Color.YCbCr, Color.RGB, "oklch"] do
        assert_palette_error(:invalid_space, fn -> to_tokens.(palette, space: space) end)
      end

      for {to_tokens, palette} <- palettes, space <- [Color.SRGB, Color.Lab, Color.Rec2020] do
        assert is_map(to_tokens.(palette, space: space))
      end
    end
  end
end
