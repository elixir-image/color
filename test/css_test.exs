defmodule Color.CSSTest do
  use ExUnit.Case, async: true

  alias Color.CSS

  describe "none keyword" do
    test "rgb(none 0 0)" do
      {:ok, c} = CSS.parse("rgb(none 0 0)")
      assert {c.r, c.g, c.b} == {+0.0, +0.0, +0.0}
    end

    test "rgb with all none channels" do
      {:ok, c} = CSS.parse("rgb(none none none)")
      assert {c.r, c.g, c.b} == {+0.0, +0.0, +0.0}
    end

    test "rgb with none alpha" do
      {:ok, c} = CSS.parse("rgb(255 0 0 / none)")
      assert c.r == 1.0
      assert c.alpha == +0.0
    end

    test "hsl with none hue" do
      {:ok, c} = CSS.parse("hsl(none 100% 50%)")
      assert c.h == +0.0
    end

    test "lab with none lightness" do
      {:ok, c} = CSS.parse("lab(none none none)")
      assert {c.l, c.a, c.b} == {+0.0, +0.0, +0.0}
    end

    test "oklch with none chroma" do
      {:ok, c} = CSS.parse("oklch(0.5 none 30)")
      assert c.l == 0.5
      assert c.c == +0.0
      assert c.h == 30.0
    end

    test "case-insensitive" do
      assert {:ok, _} = CSS.parse("rgb(NONE 0 0)")
      assert {:ok, _} = CSS.parse("rgb(None 0 0)")
    end
  end

  describe "calc()" do
    test "rgb(calc(255 / 2) 0 0)" do
      assert {:ok, c} = CSS.parse("rgb(calc(255 / 2) 0 0)")
      assert_in_delta c.r, 0.5, 0.001
    end

    test "lab with arithmetic" do
      assert {:ok, c} = CSS.parse("lab(calc(50 + 10) 0 0)")
      assert_in_delta c.l, 60.0, 0.001
    end

    test "calc with parens and precedence" do
      assert {:ok, c} = CSS.parse("rgb(calc((100 + 50) * 2 - 50) 0 0)")
      assert_in_delta c.r, 250 / 255, 0.001
    end

    test "calc with negative numbers" do
      assert {:ok, c} = CSS.parse("lab(50 calc(-30) 0)")
      assert_in_delta c.a, -30.0, 0.001
    end

    test "calc with unary plus" do
      assert {:ok, c} = CSS.parse("lab(50 calc(+30) 0)")
      assert_in_delta c.a, 30.0, 0.001
    end

    test "calc with leftover tokens is an error" do
      assert {:error, %Color.ParseError{function: "calc", reason: reason}} =
               Color.CSS.Calc.parse("1 + 2 3")

      assert reason =~ "unexpected leftover tokens"
      assert {:error, %Color.ParseError{}} = CSS.parse("rgb(calc(1 + 2 3) 0 0)")
    end

    test "calc division by zero is infinite, or NaN for 0 / 0" do
      assert Color.to_hex("rgb(calc(100 / 0) 0 0)") == {:ok, "#ff0000"}
      assert Color.to_hex("rgb(calc(-100 / 0) 0 0)") == {:ok, "#000000"}
      assert Color.to_hex("rgb(calc(0 / 0) 0 0)") == {:ok, "#000000"}
    end
  end

  describe "device-cmyk()" do
    test "percent form" do
      assert {:ok, c} = CSS.parse("device-cmyk(0% 100% 100% 0%)")
      assert {c.c, c.m, c.y, c.k} == {+0.0, 1.0, 1.0, +0.0}
    end

    test "unit form" do
      assert {:ok, c} = CSS.parse("device-cmyk(0 1 1 0)")
      assert {c.c, c.m, c.y, c.k} == {+0.0, 1.0, 1.0, +0.0}
    end

    test "with alpha slash" do
      assert {:ok, c} = CSS.parse("device-cmyk(0 1 1 0 / 50%)")
      assert c.alpha == 0.5
    end

    test "wrong arity" do
      assert {:error, _} = CSS.parse("device-cmyk(0 1 1)")
      assert {:error, _} = CSS.parse("device-cmyk(0 1 1 0 0)")
    end

    test "round-trip" do
      cmyk = %Color.CMYK{c: 0.1, m: 0.5, y: 0.9, k: 0.0}
      css = CSS.to_css(cmyk)
      assert {:ok, parsed} = CSS.parse(css)
      assert_in_delta parsed.c, cmyk.c, 0.001
      assert_in_delta parsed.m, cmyk.m, 0.001
      assert_in_delta parsed.y, cmyk.y, 0.001
      assert_in_delta parsed.k, cmyk.k, 0.001
    end
  end

  describe "color-mix()" do
    test "midpoint in oklab" do
      assert {:ok, c} = CSS.parse("color-mix(in oklab, red, blue)")
      assert c.__struct__ == Color.Oklab
      # Sanity: should be neither red nor blue
      assert c.l > 0 and c.l < 1
    end

    test "explicit percentage on second" do
      assert {:ok, c1} = CSS.parse("color-mix(in oklab, red, blue 25%)")
      assert {:ok, c2} = CSS.parse("color-mix(in oklab, red, blue 75%)")
      # 25% blue should be redder (higher a) than 75% blue
      assert c1.a > c2.a
    end

    test "explicit percentage on first" do
      assert {:ok, c1} = CSS.parse("color-mix(in oklab, red 75%, blue)")
      assert {:ok, c2} = CSS.parse("color-mix(in oklab, red 25%, blue)")
      assert c1.a > c2.a
    end

    test "in srgb" do
      assert {:ok, c} = CSS.parse("color-mix(in srgb, red, blue)")
      assert c.__struct__ == Color.SRGB
      assert_in_delta c.r, 0.5, 0.001
      assert_in_delta c.b, 0.5, 0.001
    end

    test "in lab" do
      assert {:ok, c} = CSS.parse("color-mix(in lab, red, blue)")
      assert c.__struct__ == Color.Lab
    end

    test "in oklch with cylindrical hue" do
      assert {:ok, c} = CSS.parse("color-mix(in oklch, red, blue)")
      assert c.__struct__ == Color.Oklch
    end

    test "in hsl" do
      assert {:ok, c} = CSS.parse("color-mix(in hsl, red, blue)")
      assert c.__struct__ == Color.HSL
    end

    test "in lab and lch interpolates relative to D50" do
      assert {:ok, c} = CSS.parse("color-mix(in lab, red, blue)")
      assert c.illuminant == :D50
      assert CSS.to_css(c) == "lab(41.9297% 74.5556 -21.0722)"

      assert {:ok, c} = CSS.parse("color-mix(in lch, red, blue)")
      assert c.illuminant == :D50
      assert CSS.to_css(c) == "lch(41.9297% 119.0231 351.1106)"
    end

    test "in srgb-linear interpolates linear light" do
      assert {:ok, c} = CSS.parse("color-mix(in srgb-linear, black, white)")
      assert %Color.RGB{working_space: :SRGB} = c
      assert CSS.to_css(c) == "color(srgb-linear 0.5 0.5 0.5)"
      assert Color.to_hex(c) == {:ok, "#bcbcbc"}
    end

    test "in hwb interpolates hue, whiteness and blackness" do
      assert {:ok, c} = CSS.parse("color-mix(in hwb, red, blue)")
      assert Color.to_hex(c) == {:ok, "#ff00ff"}

      assert {:ok, c} = CSS.parse("color-mix(in hwb, white, black)")
      assert Color.to_hex(c) == {:ok, "#808080"}

      assert {:ok, c} = CSS.parse("color-mix(in hwb longer hue, red, blue)")
      assert Color.to_hex(c) == {:ok, "#00ff00"}
    end

    test "in the gamma-encoded RGB spaces interpolates encoded values" do
      assert {:ok, c} = CSS.parse("color-mix(in display-p3, red, blue)")
      assert CSS.to_css(c) == "color(display-p3 0.4588 0.1002 0.5491)"

      assert {:ok, c} = CSS.parse("color-mix(in rec2020, red, blue)")
      assert CSS.to_css(c) == "color(rec2020 0.5469 0.2416 0.5677)"

      assert {:ok, c} = CSS.parse("color-mix(in prophoto-rgb, red, blue)")
      assert CSS.to_css(c) == "color(prophoto-rgb 0.5193 0.2067 0.5132)"

      assert {:ok, c} = CSS.parse("color-mix(in a98-rgb, red, blue)")
      assert CSS.to_css(c) == "color(a98-rgb 0.4293 0 0.4905)"
    end

    test "in xyz adapts both colors to the space's white" do
      assert {:ok, c} = CSS.parse("color-mix(in xyz, lab(50% 0 0), lab(50% 0 0))")
      assert c.illuminant == :D65
      assert Color.to_hex(c) == {:ok, "#777777"}

      assert {:ok, c} = CSS.parse("color-mix(in xyz-d50, white, white)")
      assert c.illuminant == :D50
      assert Color.to_hex(c) == {:ok, "#ffffff"}
    end

    test "premultiplies alpha" do
      assert {:ok, c} = CSS.parse("color-mix(in srgb, rgb(255 0 0 / 0), blue)")
      assert CSS.to_css(c) == "rgb(0 0 255 / 0.5)"

      assert {:ok, c} = CSS.parse("color-mix(in srgb, rgb(255 0 0 / 0.2), rgb(0 0 255 / 0.8))")
      assert CSS.to_css(c) == "rgb(51 0 204 / 0.5)"

      assert {:ok, c} = CSS.parse("color-mix(in oklch, rgb(255 0 0 / 0.2), rgb(0 0 255 / 0.8))")
      assert_in_delta c.alpha, 0.5, 1.0e-9
    end

    test "an achromatic color takes the other color's hue" do
      for {space, blue_space} <- [{"oklch", Color.Oklch}, {"lch", Color.LCHab}] do
        assert {:ok, c} = CSS.parse("color-mix(in #{space}, white, blue)")
        assert {:ok, blue} = CSS.parse("#{space}(from blue l c h)")
        assert c.__struct__ == blue_space
        assert_in_delta c.h, blue.h, 1.0e-6, space
      end

      assert {:ok, c} = CSS.parse("color-mix(in hsl, white, blue)")
      assert CSS.to_css(c) == "hsl(240 50% 75%)"

      assert {:ok, c} = CSS.parse("color-mix(in hwb, white, blue)")
      assert Color.to_hex(c) == {:ok, "#8080ff"}
    end

    test "with hex colors" do
      assert {:ok, c} = CSS.parse("color-mix(in oklab, #ff0000, #0000ff)")
      assert c.__struct__ == Color.Oklab
    end

    test "with nested function colors" do
      assert {:ok, c} = CSS.parse("color-mix(in oklab, rgb(255 0 0), rgb(0 0 255))")
      assert c.__struct__ == Color.Oklab
    end

    test "unknown space" do
      assert {:error, _} = CSS.parse("color-mix(in nonsense, red, blue)")
    end

    test "wrong arg count" do
      assert {:error, _} = CSS.parse("color-mix(in oklab, red)")
      assert {:error, _} = CSS.parse("color-mix(in oklab)")
    end

    test "missing in keyword" do
      assert {:error, _} = CSS.parse("color-mix(oklab, red, blue)")
    end
  end

  describe "color-mix() percentages that do not sum to 100%" do
    # Each hex is what Chrome 156 renders for the same CSS.
    test "are scaled, with the alpha unchanged when they sum to more" do
      for {css, hex} <- [
            {"color-mix(in srgb, red 80%, blue 60%)", "#92006d"},
            {"color-mix(in srgb, red 100%, blue 100%)", "#800080"},
            {"color-mix(in srgb, red 99%, blue 2%)", "#fa0005"},
            {"color-mix(in srgb-linear, red 80%, blue 60%)", "#c700af"},
            {"color-mix(in display-p3, red 80%, blue 60%)", "#920a81"},
            {"color-mix(in prophoto-rgb, red 80%, blue 60%)", "#c6038e"},
            {"color-mix(in lab, red 80%, blue 60%)", "#cc0078"},
            {"color-mix(in oklab, red 80%, blue 60%)", "#9d5394"},
            {"color-mix(in xyz, red 80%, blue 60%)", "#c700af"},
            {"color-mix(in xyz-d50, red 80%, blue 60%)", "#c700af"},
            {"color-mix(in hsl, red 80%, blue 60%)", "#ff00db"},
            {"color-mix(in hwb, red 80%, blue 60%)", "#ff00db"},
            {"color-mix(in lch, red 80%, blue 60%)", "#fe0074"},
            {"color-mix(in oklch, red 80%, blue 60%)", "#c900af"},
            {"color-mix(in hsl, hsl(120deg 10% 20%) 30%, hsl(30deg 30% 40%) 90%)", "#706a43"},
            {"rgb(from color-mix(in srgb, red 80%, blue 60%) r g b)", "#92006d"},
            {"color(from color-mix(in srgb, red 80%, blue 60%) srgb r g b)", "#92006d"},
            {"color-mix(in srgb, color-mix(in srgb, red 80%, blue 60%) 90%, lime 90%)", "#498037"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end
    end

    # Each alpha is the one Chrome 156 computes for the same CSS.
    test "multiply the alpha by the sum only when they sum to less" do
      for {css, alpha} <- [
            {"color-mix(in srgb, rgb(255 0 0 / 0.5) 100%, rgb(0 0 255 / 0.8) 100%)", 0.65},
            {"color-mix(in oklch, rgb(255 0 0 / 0.5) 100%, rgb(0 0 255 / 0.8) 100%)", 0.65},
            {"color-mix(in srgb, rgb(255 0 0 / 0.5) 20%, blue 30%)", 0.4},
            {"color-mix(in srgb, red 20%, blue 30%)", 0.5},
            {"color-mix(in srgb, red 0%, blue 50%)", 0.5},
            {"color-mix(in srgb, red 0%, blue 0%)", 0.0}
          ] do
        assert {:ok, color} = CSS.parse(css)
        assert_in_delta color.alpha, alpha, 1.0e-12, css
      end
    end
  end

  describe "the position and range of a color-mix() percentage" do
    test "the percentage comes before or after the color" do
      for mix <- [
            "red 40%, blue",
            "40% red, blue",
            "40% red, 60% blue",
            "red 40%, 60% blue",
            "calc(20% + 20%) red, blue",
            "red, blue calc(60%)"
          ] do
        assert {:ok, "#660099"} = Color.to_hex("color-mix(in srgb, #{mix})"), mix
      end

      assert {:ok, "#80008066"} =
               Color.to_hex("color-mix(in srgb, 40% rgb(255 0 0 / 0.5), blue 20%)")
    end

    test "a percentage outside 0% to 100% is an error, and a calc() is clamped" do
      for mix <- ["red 150%, blue", "red -10%, blue", "150% red, blue", "red, blue 100.1%"] do
        assert {:error, %Color.ParseError{function: "color-mix", reason: reason}} =
                 CSS.parse("color-mix(in srgb, #{mix})")

        assert reason =~ "outside the range 0% to 100%"
      end

      assert {:ok, "#ff0000"} = Color.to_hex("color-mix(in srgb, red 100%, blue)")
      assert {:ok, "#0000ff"} = Color.to_hex("color-mix(in srgb, red 0%, blue)")
      assert {:ok, "#ff0000"} = Color.to_hex("color-mix(in srgb, red calc(150%), blue)")
      assert {:ok, "#0000ff"} = Color.to_hex("color-mix(in srgb, red calc(-10%), blue)")
    end

    test "two percentages, a percentage alone and a number are errors" do
      for mix <- [
            "40% red 20%, blue",
            "red 40% 20%, blue",
            "40%, blue",
            ", blue",
            "red 0.4, blue",
            "red calc(0.4), blue",
            "red calc(NaN), blue"
          ] do
        assert {:error, _} = CSS.parse("color-mix(in srgb, #{mix})"), mix
      end
    end
  end

  describe "the hue method of color-mix()" do
    test "every method is read, in any letter case" do
      for {method, hex} <- [
            {"", "#ff00ff"},
            {" shorter hue", "#ff00ff"},
            {" longer hue", "#00ff00"},
            {" LONGER HUE", "#00ff00"},
            {" increasing hue", "#00ff00"},
            {" decreasing hue", "#ff00ff"}
          ] do
        assert {:ok, ^hex} = Color.to_hex("color-mix(in hsl#{method}, red, blue)"), method
      end
    end

    test "an unknown or incomplete method, or a method for a space without a hue, is an error" do
      for method <- [
            "hsl junk stuff",
            "hsl shorter",
            "hsl hue",
            "hsl longer hue extra",
            "hwb specified hue",
            "srgb shorter hue",
            "lab longer hue",
            "xyz longer hue",
            "srgb 20%"
          ] do
        assert {:error, %Color.ParseError{function: "color-mix"}} =
                 CSS.parse("color-mix(in #{method}, red, blue)"),
               method
      end
    end
  end

  describe "whitespace" do
    test "a carriage return and a form feed separate values, as a newline does" do
      for space <- [" ", "\t", "\n", "\r", "\f", "\r\n"] do
        for css <- ["rgb(255 0 0)", "rgb( 255 0 0 )", "rgb(255, 0, 0)", "hsl(0deg 100% 50%)"] do
          css = String.replace(css, " ", space)
          assert {:ok, "#ff0000"} = Color.to_hex(css), inspect(css)
        end

        mix = String.replace("color-mix(in srgb, red 40%, blue)", " ", space)
        assert {:ok, "#660099"} = Color.to_hex(mix), inspect(mix)
      end
    end

    test "a vertical tab and a no-break space do not" do
      for space <- ["\v", "\u00A0"] do
        assert {:error, _} = CSS.parse("rgb(255#{space}0#{space}0)")
      end
    end
  end

  describe "relative color syntax" do
    test "rgb(from red r g b) is the same color" do
      assert {:ok, c} = CSS.parse("rgb(from red r g b)")
      assert_in_delta c.r, 1.0, 0.001
      assert_in_delta c.g, 0.0, 0.001
      assert_in_delta c.b, 0.0, 0.001
    end

    test "rgb(from red 0 g b) zeroes red channel" do
      assert {:ok, c} = CSS.parse("rgb(from red 0 g b)")
      assert_in_delta c.r, 0.0, 0.001
    end

    test "swapping channels" do
      assert {:ok, c} = CSS.parse("rgb(from red b g r)")
      assert_in_delta c.r, 0.0, 0.001
      assert_in_delta c.b, 1.0, 0.001
    end

    test "calc() referencing component" do
      assert {:ok, c} = CSS.parse("oklch(from red calc(l + 0.1) c h)")
      assert {:ok, src} = CSS.parse("red")
      {:ok, src_oklch} = Color.convert(src, Color.Oklch)
      assert_in_delta c.l, src_oklch.l + 0.1, 0.001
      assert_in_delta c.c, src_oklch.c, 0.001
    end

    test "hsl from named color" do
      assert {:ok, c} = CSS.parse("hsl(from rebeccapurple h s l)")
      assert {:ok, src_hsl} = Color.convert(%Color.SRGB{r: 0.4, g: 0.2, b: 0.6}, Color.HSL)
      assert_in_delta c.h, src_hsl.h, 0.001
    end

    test "lab from hex binds the D50 Lab components" do
      assert {:ok, c} = CSS.parse("lab(from #ff0000 l a b)")
      assert c.illuminant == :D50
      assert {:ok, xyz} = Color.convert(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0}, Color.XYZ)
      assert {:ok, d50} = Color.XYZ.adapt(xyz, :D50)
      assert {:ok, src_lab} = Color.Lab.from_xyz(d50)
      assert_in_delta c.l, src_lab.l, 1.0e-9
      assert_in_delta c.a, src_lab.a, 1.0e-9
      assert_in_delta c.b, src_lab.b, 1.0e-9
    end

    test "lab and lch from a color round-trip it" do
      assert {:ok, c} = CSS.parse("lab(from red l a b)")
      assert Color.to_hex(c) == {:ok, "#ff0000"}
      assert {:ok, c} = CSS.parse("lch(from teal l c h)")
      assert Color.to_hex(c) == {:ok, "#008080"}
    end

    test "color() binds channels in the space it names" do
      assert {:ok, %Color.SRGB{r: r, g: g, b: b}} = CSS.parse("color(from red srgb r g b)")
      assert {r, g, b} == {1.0, 0.0, 0.0}

      assert {:ok, c} = CSS.parse("color(from red display-p3 r g b)")
      assert Color.to_hex(c) == {:ok, "#ff0000"}
      assert CSS.to_css(c) == "color(display-p3 0.9175 0.2003 0.1386)"

      assert {:ok, c} = CSS.parse("color(from red xyz-d50 x y z)")
      assert c.illuminant == :D50
      assert Color.to_hex(c) == {:ok, "#ff0000"}
    end

    test "color() from a color with an unknown space is an error" do
      assert {:error, %Color.ParseError{}} = CSS.parse("color(from red bogus r g b)")
      assert {:error, %Color.ParseError{}} = CSS.parse("color(from red)")
    end

    test "alpha can be referenced" do
      assert {:ok, c} = CSS.parse("rgb(from rgb(100 50 25 / 50%) r g b / alpha)")
      assert_in_delta c.alpha, 0.5, 0.001
    end

    test "calc(alpha * 2) clamped or kept" do
      assert {:ok, c} = CSS.parse("rgb(from rgb(0 0 0 / 25%) 0 0 0 / calc(alpha * 2))")
      assert_in_delta c.alpha, 0.5, 0.001
    end

    test "missing source color is an error" do
      assert {:error, _} = CSS.parse("rgb(from)")
    end
  end

  describe "color() predefined RGB spaces" do
    test "display-p3, rec2020 and prophoto-rgb channels are gamma-encoded" do
      assert {:ok, c} = CSS.parse("color(display-p3 0.5 0.5 0.5)")
      assert %Color.RGB{working_space: :P3_D65} = c
      assert Color.to_hex(c) == {:ok, "#808080"}

      assert {:ok, c} = CSS.parse("color(rec2020 0.5 0.5 0.5)")
      assert %Color.RGB{working_space: :Rec2020} = c
      assert Color.to_hex(c) == {:ok, "#787878"}

      assert {:ok, c} = CSS.parse("color(prophoto-rgb 0.5 0.5 0.5)")
      assert %Color.RGB{working_space: :ProPhoto} = c
      assert Color.to_hex(c) == {:ok, "#929292"}
    end

    test "rec2020 is a 2.4 gamma, negative channels mirrored" do
      assert {:ok, c} = CSS.parse("color(rec2020 -0.5 0.5 1.5)")
      assert_in_delta c.r, -:math.pow(0.5, 2.4), 1.0e-12
      assert_in_delta c.g, :math.pow(0.5, 2.4), 1.0e-12
      assert_in_delta c.b, :math.pow(1.5, 2.4), 1.0e-12
      assert CSS.to_css(c) == "color(rec2020 -0.5 0.5 1.5)"
    end

    test "a Color.Rec2020 keeps the BT.2020 curve and is written with the CSS one" do
      gray = %Color.Rec2020{r: 0.5, g: 0.5, b: 0.5}
      assert Color.to_hex(gray) == {:ok, "#8b8b8b"}

      {:ok, rec2020} = Color.convert("#787878", Color.Rec2020)
      assert CSS.to_css(rec2020) == "color(rec2020 0.4982 0.4982 0.4982)"
      assert {:ok, back} = CSS.parse(CSS.to_css(rec2020))
      assert Color.to_hex(back) == {:ok, "#787878"}

      token = Color.DesignTokens.encode(rec2020)
      assert token["components"] == [0.498188, 0.498188, 0.498188]
      assert {:ok, decoded} = Color.DesignTokens.decode(token)
      assert Color.to_hex(decoded) == {:ok, "#787878"}
    end

    test "srgb-linear channels are linear" do
      assert {:ok, %Color.RGB{working_space: :SRGB, r: 0.5}} =
               CSS.parse("color(srgb-linear 0.5 0.5 0.5)")
    end

    test "white is white in every space" do
      for space <- ["srgb", "srgb-linear", "display-p3", "rec2020", "a98-rgb", "prophoto-rgb"] do
        assert {:ok, c} = CSS.parse("color(#{space} 1 1 1)")
        assert Color.to_hex(c) == {:ok, "#ffffff"}, space
      end
    end

    test "to_css writes each space encoded as it parses" do
      for css <- [
            "color(display-p3 0.5 0.25 1)",
            "color(rec2020 0.5 0.25 1)",
            "color(prophoto-rgb 0.5 0.01 1)",
            "color(srgb-linear 0.5 0.25 1)",
            "color(a98-rgb 0.5 0.25 1)",
            "color(display-p3 -0.1 0.5 1.1)"
          ] do
        assert {:ok, c} = CSS.parse(css)
        assert CSS.to_css(c) == css
      end
    end

    test "to_css writes linear sRGB as srgb-linear" do
      rgb = %Color.RGB{r: 0.2, g: 0.2, b: 0.2, working_space: :SRGB}
      assert CSS.to_css(rgb) == "color(srgb-linear 0.2 0.2 0.2)"
    end

    test "to_css writes a linear Adobe RGB color as a98-rgb, encoded" do
      rgb = %Color.RGB{
        r: 0.21775552814439456,
        g: 0.21775552814439456,
        b: 0.21775552814439456,
        working_space: :Adobe
      }

      assert CSS.to_css(rgb) == "color(a98-rgb 0.5 0.5 0.5)"
    end

    test "to_css writes a working space CSS cannot name as xyz-d65" do
      rgb = %Color.RGB{r: 1.0, g: 1.0, b: 1.0, working_space: :Rec709}
      assert CSS.to_css(rgb) == "color(xyz-d65 0.9505 1 1.0888)"
    end

    test "to_css writes a Color.Rec2020 struct as rec2020" do
      assert CSS.to_css(%Color.Rec2020{r: 1.0, g: 0.0, b: 0.0}) == "color(rec2020 1 0 0)"
    end
  end

  describe "to_css white points" do
    test "lab and lch are written relative to D50" do
      d50 = %Color.Lab{l: 50.0, a: 40.0, b: 30.0, illuminant: :D50}
      assert CSS.to_css(d50) == "lab(50% 40 30)"

      d65 = %Color.Lab{l: 50.0, a: 40.0, b: 30.0, illuminant: :D65}
      assert {:ok, back} = CSS.parse(CSS.to_css(d65))
      assert Color.to_hex(back) == Color.to_hex(d65)

      lch = %Color.LCHab{l: 50.0, c: 40.0, h: 30.0, illuminant: :D65}
      assert {:ok, back} = CSS.parse(CSS.to_css(lch))
      assert Color.to_hex(back) == Color.to_hex(lch)
    end

    test "xyz with a white other than D50 or D65 is adapted to D65" do
      xyz = %Color.XYZ{x: 0.5, y: 0.5, z: 0.5, illuminant: :A, observer_angle: 2}
      assert CSS.to_css(xyz) =~ "color(xyz-d65 "
      assert {:ok, back} = CSS.parse(CSS.to_css(xyz))
      assert Color.to_hex(back) == Color.to_hex(xyz)
    end
  end

  describe "hex token (regression)" do
    test "hex still parses outside functions" do
      assert {:ok, c} = CSS.parse("#ff0000")
      assert {c.r, c.g, c.b} == {1.0, +0.0, +0.0}
    end
  end

  describe "named colors" do
    test "named color via parse" do
      assert {:ok, %Color.SRGB{}} = CSS.parse("rebeccapurple")
    end

    test "transparent is transparent black" do
      for input <- ["transparent", "Transparent", "TRANSPARENT"] do
        assert {:ok, %Color.SRGB{r: +0.0, g: +0.0, b: +0.0, alpha: +0.0}} = CSS.parse(input)
      end

      assert {:ok, %Color.SRGB{alpha: +0.0}} = Color.new(:transparent)
      assert {:ok, %Color.SRGB{alpha: +0.0}} = Color.SRGB.parse("transparent")
      assert Color.to_hex("transparent") == {:ok, "#00000000"}
      assert Color.to_css("transparent") == {:ok, "rgb(0 0 0 / 0)"}
    end

    test "other named colors are opaque" do
      assert {:ok, %Color.SRGB{alpha: nil}} = CSS.parse("black")
      assert {:ok, %Color.SRGB{alpha: nil}} = Color.new(:black)
    end

    test "transparent mixes as transparent black" do
      assert {:ok, c} = CSS.parse("color-mix(in srgb, transparent, red)")
      assert CSS.to_css(c) == "rgb(255 0 0 / 0.5)"
    end
  end

  describe "to_css for CMYK" do
    test "round trips" do
      cmyk = %Color.CMYK{c: 0.0, m: 1.0, y: 1.0, k: 0.0}
      assert "device-cmyk(0% 100% 100% 0%)" = CSS.to_css(cmyk)
    end
  end

  describe "a value that is not a string" do
    test "parse/1, Tokenizer.tokenize/1 and Calc.parse/1 return an error" do
      for value <- [nil, :red, 1, ~c"red"] do
        assert {:error, %Color.InvalidColorError{}} = CSS.parse(value)
        assert {:error, %Color.ParseError{}} = Color.CSS.Tokenizer.tokenize(value)
        assert {:error, %Color.ParseError{}} = Color.CSS.Calc.parse(value)
      end
    end
  end

  describe "a malformed string" do
    test "that is not valid UTF-8 is an error" do
      for string <- [<<255>>, "rgb(1 2 " <> <<255>> <> ")", "color-mix(in lab, red, " <> <<255>>] do
        assert {:error, _} = CSS.parse(string)
        assert {:error, _} = Color.CSS.Tokenizer.tokenize(string)
        assert {:error, _} = Color.CSS.Calc.parse(string)
        assert {:error, _} = Color.to_hex(string)
      end
    end

    test "with something other than a color after `from` or in color-mix() is an error" do
      for source <- ["30deg", "none", "1", "50%", "/"] do
        assert {:error, _} = CSS.parse("rgb(from #{source} r g b)")
        assert {:error, _} = CSS.parse("color(from #{source} srgb r g b)")
        assert {:error, _} = CSS.parse("color-mix(in lab, #{source}, red)")
      end
    end
  end

  describe "an alpha outside [0, 1]" do
    test "is clamped at parse time, as CSS Color 4 and browsers do" do
      for {css, alpha} <- [
            {"rgb(255 0 0 / 2)", 1.0},
            {"rgba(255,0,0,1.5)", 1.0},
            {"rgb(255 0 0 / 150%)", 1.0},
            {"lab(50 0 0 / 2)", 1.0},
            {"color(srgb 1 0 0 / 2)", 1.0},
            {"hsl(120 50% 50% / -1)", 0.0},
            {"oklch(0.5 0.1 30 / -20%)", 0.0},
            {"device-cmyk(0 1 1 0 / 3)", 1.0},
            {"rgb(from red r g b / calc(alpha * 2))", 1.0},
            {"rgb(from red r g b / calc(alpha - 2))", 0.0}
          ] do
        assert {:ok, color} = CSS.parse(css)
        assert color.alpha == alpha, css
        assert {:ok, _hex} = Color.to_hex(css)
      end
    end

    test "to_css and to_hex agree" do
      assert {:ok, opaque} = CSS.parse("rgb(255 0 0 / 2)")
      assert CSS.to_css(opaque) == "rgb(255 0 0)"
      assert Color.to_hex("rgb(255 0 0 / 2)") == {:ok, "#ff0000"}

      assert {:ok, clear} = CSS.parse("rgb(255 0 0 / -1)")
      assert CSS.to_css(clear) == "rgb(255 0 0 / 0)"
      assert Color.to_hex("rgb(255 0 0 / -1)") == {:ok, "#ff000000"}
    end
  end

  describe "lightness and chroma outside their range" do
    # Each hex is what Chrome 156 renders for the same CSS.
    test "are clamped at parse time, as CSS Color 4 and browsers do" do
      for {css, hex} <- [
            {"oklch(0.5 -0.1 30)", "#636363"},
            {"oklch(from #336699 l calc(c - 0.2) h)", "#636363"},
            {"lch(from #336699 l calc(c - 50) h)", "#626262"},
            {"lch(50 -20 30)", "#777777"},
            {"lab(-10 20 30)", "#2a0000"},
            {"lab(150 0 0)", "#ffffff"},
            {"oklab(-0.2 0.1 0)", "#010000"},
            {"oklab(1.5 0 0)", "#ffffff"},
            {"lch(-10 20 30)", "#220000"},
            {"oklch(1.4 0.1 30)", "#ffe6d7"},
            {"oklch(-10% 0.1 30)", "#010000"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end

      assert {:ok, %Color.Oklch{l: 1.0, c: +0.0}} = CSS.parse("oklch(1.4 -0.1 30)")
      assert {:ok, %Color.LCHab{l: +0.0, c: +0.0}} = CSS.parse("lch(-10 -20 30)")
      assert {:ok, %Color.Lab{l: 100.0}} = CSS.parse("lab(110% 0 0)")
      assert {:ok, %Color.Oklab{l: +0.0}} = CSS.parse("oklab(-0.2 0 0)")
    end

    # Each hex is what Chrome 156 renders for the same CSS.
    test "hsl() saturation is clamped to zero from below, and not from above" do
      for {css, hex} <- [
            {"hsl(30 -50% 50%)", "#808080"},
            {"hsl(30 -50 50)", "#808080"},
            {"hsla(30, -50%, 50%, 0.5)", "#80808080"},
            {"hsl(30 calc(-50%) 50%)", "#808080"},
            {"hsl(30 calc(-infinity) 50%)", "#808080"},
            {"color-mix(in hsl, hsl(30 -50% 50%), hsl(30 -50% 50%))", "#808080"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end

      assert {:ok, %Color.HSL{s: 1.5}} = CSS.parse("hsl(30 150% 50%)")
    end

    # Chrome 156 gives the same channels for each.
    test "the saturation of a relative hsl() is not clamped" do
      for {css, channels} <- [
            {"hsl(from color(srgb 1.5 1.2 1.3) h s l)", {1.5, 1.2, 1.3}},
            {"hsl(from color(srgb -0.5 -0.2 -0.3) h s l)", {-0.5, -0.2, -0.3}},
            {"hsl(from red h -50% l)", {0.25, 0.75, 0.75}}
          ] do
        {r, g, b} = channels
        assert {:ok, color} = CSS.parse(css)
        assert {:ok, srgb} = Color.convert(color, Color.SRGB)
        assert_in_delta srgb.r, r, 1.0e-9, css
        assert_in_delta srgb.g, g, 1.0e-9, css
        assert_in_delta srgb.b, b, 1.0e-9, css
      end
    end
  end

  describe "comma and space separators" do
    # Each hex is what Chrome 156 renders for the same CSS.
    test "the legacy and modern forms parse" do
      for {css, hex} <- [
            {"rgb(1, 2, 3)", "#010203"},
            {"rgb(1 , 2 , 3)", "#010203"},
            {"rgb(1 2% 3)", "#010503"},
            {"rgb(calc(50%), 0%, 0%)", "#800000"},
            {"rgb(10, 20, 30, calc(50%))", "#0a141e80"},
            {"hsl(30, 50%, 50%)", "#bf8040"},
            {"hsl(30deg, calc(50%), 50%)", "#bf8040"},
            {"hsla(30, 50%, 50%, 50%)", "#bf804080"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end

      assert {:ok, %Color.CMYK{k: 1.0, alpha: nil}} = CSS.parse("device-cmyk(0, 0, 0, 1)")
    end

    # Chrome 156 rejects each of these, other than `device-cmyk()`,
    # which it does not implement and CSS Color 5 rejects.
    test "a form CSS does not define is an error" do
      for css <- [
            "rgb(1,2 3)",
            "rgb(1 2,3)",
            "rgb(1 2 3, 0.5)",
            "rgba(1,2,3 / 0.5)",
            "rgb(,1,2,3)",
            "rgb(1,,2,3)",
            "rgb(1,2,3,)",
            "rgb(1, 2)",
            "rgb(,)",
            "rgb(1, 2%, 3)",
            "rgb(1deg, 2, 3)",
            "rgb(none, 0, 0)",
            "rgb(1, 2, 3, none)",
            "rgb(calc(50%), 0, 0)",
            "rgb(from red, r, g, b)",
            "rgb(from red r, g, b)",
            "hsl(30, 50, 50)",
            "hsl(30, 50%, 50)",
            "hsl(30, calc(50), 50%)",
            "hsl(50%, 50%, 50%)",
            "hwb(30, 10%, 20%)",
            "lab(50, 0, 0)",
            "lch(50, 0, 0)",
            "oklab(0.5, 0, 0)",
            "oklch(0.5, 0.1, 30)",
            "color(srgb, 1, 0, 0)",
            "color(from red, srgb r g b)",
            "device-cmyk(0%, 0%, 0%, 100%)",
            "device-cmyk(0, 0, 0, 1, 0.5)"
          ] do
        assert {:error, %Color.ParseError{}} = CSS.parse(css), css
      end
    end

    test "the modern form takes its alpha only after a slash" do
      for css <- ["rgba(255 0 0 0.5)", "hsl(30 50% 50% 0.5)", "hwb(30 10% 20% 0.5)"] do
        assert {:error, %Color.ParseError{}} = CSS.parse(css), css
      end
    end

    test "a calc() that does not parse reports its own error" do
      assert {:error, %Color.ParseError{function: "calc"}} = CSS.parse("rgb(calc(5 +), 2, 3)")
    end
  end

  describe "to_css/2 with a color that is not valid" do
    test "raises the error Color.to_css/2 returns" do
      for color <- [
            %Color.SRGB{},
            %Color.CMYK{},
            %Color.Oklab{l: 1.0e307, a: 0.0, b: 0.0},
            %Color.LCHab{l: "x", c: 1.0, h: 1.0}
          ] do
        assert {:error, %exception{}} = Color.to_css(color)
        assert_raise exception, fn -> CSS.to_css(color) end
      end
    end
  end

  describe "to_css/2 with a negative saturation or chroma" do
    test "hsl() of a color outside the sRGB gamut reads back as the same color" do
      assert {:ok, "hsl(189.1846 395.0526% 102.6045%)" = css} =
               Color.to_css("oklch(1 0.05 30)", as: :hsl)

      assert {:ok, "#fff3eb"} = Color.to_hex(css)
      assert {:ok, "#fff3eb"} = Color.to_hex("oklch(1 0.05 30)")

      for l <- [0.02, 0.3, 0.6, 0.9, 1.0], c <- [0.02, 0.05, 0.15, 0.4], h <- 0..330//30 do
        {:ok, srgb} = Color.convert(%Color.Oklch{l: l, c: c, h: h * 1.0}, Color.SRGB)
        {:ok, css} = Color.to_css(srgb, as: :hsl)
        {:ok, read} = Color.convert(css, Color.SRGB)

        refute css =~ ~r/^hsl\(\S+ -/, css
        assert_in_delta read.r, srgb.r, 1.0e-3, css
        assert_in_delta read.g, srgb.g, 1.0e-3, css
        assert_in_delta read.b, srgb.b, 1.0e-3, css
      end
    end

    test "is written as the positive one at the opposite hue" do
      for {color, css} <- [
            {%Color.HSL{h: 0.1, s: -0.5, l: 0.5}, "hsl(216 50% 50%)"},
            {%Color.HSL{h: 0.9, s: -4.0, l: 1.02}, "hsl(144 400% 102%)"},
            {%Color.Oklch{l: 0.6, c: -0.1, h: 30.0}, "oklch(60% 0.1 210)"},
            {%Color.LCHab{l: 50.0, c: -30.0, h: 200.0, illuminant: :D50}, "lch(50% 30 20)"}
          ] do
        assert {:ok, ^css} = Color.to_css(color)
        assert Color.to_hex(css) == Color.to_hex(color)
      end
    end
  end

  describe "colors outside the sRGB gamut" do
    # The channels are those Chrome 156 computes for the same CSS.
    test "have the negative sRGB channels CSS defines" do
      for {css, {r, g, b}} <- [
            {"color(display-p3 0 1 0)", {-0.5118, 1.0183, -0.3107}},
            {"color(display-p3 1 0 0)", {1.0930, -0.2267, -0.1501}},
            {"color(prophoto-rgb 0 1 0)", {-0.8691, 1.0958, -0.4279}},
            {"color(a98-rgb 0 1 0)", {-0.6640, 1.0000, -0.2292}}
          ],
          function <- ["rgb(from #{css} r g b)", "color(from #{css} srgb r g b)"] do
        assert {:ok, %Color.SRGB{} = srgb} = CSS.parse(function)
        assert_in_delta srgb.r, r, 1.0e-3, function
        assert_in_delta srgb.g, g, 1.0e-3, function
        assert_in_delta srgb.b, b, 1.0e-3, function
      end
    end

    test "are read from negative sRGB channels" do
      assert {:ok, %Color.RGB{} = rgb} =
               CSS.parse("color(from color(srgb -0.5 1 0.2) srgb-linear r g b)")

      assert_in_delta rgb.r, -0.214041, 1.0e-6
      assert_in_delta rgb.g, 1.0, 1.0e-6
      assert_in_delta rgb.b, 0.033105, 1.0e-6
    end

    test "mix and take part in calc()" do
      green = "color(display-p3 0 1 0)"

      assert Color.to_hex("color-mix(in srgb, #{green}, white)") == {:ok, "#3eff58"}
      assert Color.to_hex("rgb(from #{green} calc(r + 150) g b)") == {:ok, "#14ff00"}
    end

    test "write a Color.Rec2020 with the sign of each channel" do
      {:ok, rec2020} = Color.convert("color(prophoto-rgb 0 1 0)", Color.Rec2020)
      css = Color.to_css!(rec2020)
      {:ok, xyz} = Color.convert(rec2020, Color.XYZ)
      {:ok, parsed} = Color.convert(css, Color.XYZ)

      assert_in_delta parsed.x, xyz.x, 1.0e-3
      assert_in_delta parsed.y, xyz.y, 1.0e-3
      assert_in_delta parsed.z, xyz.z, 1.0e-3
    end
  end

  describe "an hsl() or hwb() hue many turns away" do
    test "is the same color as the hue within one turn" do
      for {css, hex} <- [
            {"hwb(750 0% 0%)", "#ff8000"},
            {"hwb(610 0% 0%)", "#2b00ff"},
            {"hwb(-300 0% 0%)", "#ffff00"},
            {"hwb(720 0% 0%)", "#ff0000"},
            {"hwb(-2turn 10% 20%)", "#cc1a1a"},
            {"hwb(from red calc(h + 750) w b)", "#ff8000"},
            {"color-mix(in hwb, hwb(750 0% 0%), hwb(750 0% 0%))", "#ff8000"},
            {"hsl(750 100% 50%)", "#ff8000"},
            {"hsl(-300 100% 50%)", "#ffff00"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end
    end

    test "leaves every hwb() channel between 0 and 1" do
      for hue <- -2000..2000//7 do
        assert {:ok, %Color.SRGB{r: r, g: g, b: b}} = CSS.parse("hwb(#{hue} 0% 0%)")

        for channel <- [r, g, b] do
          assert channel >= 0.0 and channel <= 1.0, "hwb(#{hue} 0% 0%)"
        end
      end
    end
  end

  describe "unitless hsl() and hwb()" do
    test "a number is the same as the percentage" do
      for {css, hex} <- [
            {"hsl(30 50 50)", "#bf8040"},
            {"hsl(30 50% 50)", "#bf8040"},
            {"hsl(30 calc(50%) calc(50))", "#bf8040"},
            {"hsla(30 50 50 / 0.5)", "#bf804080"},
            {"hwb(30 10 20)", "#cc731a"},
            {"hwb(30 10% 20)", "#cc731a"},
            {"hwb(30 60 60)", "#808080"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end
    end

    test "an angle is an error" do
      assert {:error, %Color.ParseError{}} = CSS.parse("hsl(30 50deg 50%)")
      assert {:error, %Color.ParseError{}} = CSS.parse("hwb(30 10 20deg)")
    end
  end

  describe "calc() constants and types" do
    # Each hex is what Chrome 156 renders for the same CSS, other than
    # the red under a zero alpha, which its canvas does not keep.
    test "match browsers" do
      for {css, hex} <- [
            {"rgb(calc(infinity) 0 0)", "#ff0000"},
            {"rgb(calc(INFINITY), 0, 0)", "#ff0000"},
            {"rgb(calc(-infinity) calc(infinity) calc(NaN))", "#00ff00"},
            {"rgb(calc(infinity * 0) 0 0)", "#000000"},
            {"rgb(calc(infinity - infinity) 0 0)", "#000000"},
            {"rgb(calc(1 / -0) 0 0)", "#000000"},
            {"rgb(calc(e * 50) 0 0)", "#880000"},
            {"rgb(calc(PI * 50) 0 0)", "#9d0000"},
            {"rgb(from red calc(r * infinity) g b)", "#ff0000"},
            {"rgb(255 0 0 / calc(infinity))", "#ff0000"},
            {"rgb(255 0 0 / calc(NaN))", "#ff000000"},
            {"hsl(calc(infinity) 50% 50%)", "#bf4040"},
            {"hsl(calc(NaN) 50% 50%)", "#bf4040"},
            {"hsl(120 calc(infinity) 50%)", "#00ff00"},
            {"lab(calc(-infinity) 0 0)", "#000000"},
            {"lab(50 calc(NaN) 0)", "#777777"},
            {"oklch(calc(infinity) 0.1 30)", "#ffe6d7"},
            {"rgb(calc(50%) 0 0)", "#800000"},
            {"rgb(calc(100% / 2) 0 0)", "#800000"},
            {"rgb(calc(infinity * 1%) 0 0)", "#ff0000"},
            {"rgb(255 0 0 / calc(50%))", "#ff000080"},
            {"oklch(calc(50%) 0.1 30)", "#944b40"},
            {"hsl(from red h calc(s - 50) l)", "#bf4040"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end
    end

    test "an infinite channel with no bound parses and is an error to convert" do
      for css <- ["oklch(0.5 calc(infinity) 30)", "lab(50 calc(infinity) 0)"] do
        assert {:ok, _color} = CSS.parse(css)
        assert {:error, %Color.InvalidColorError{}} = Color.to_hex(css)
      end
    end

    test "a constant outside calc() and a percentage hue are errors" do
      assert {:error, %Color.ParseError{}} = CSS.parse("rgb(infinity 0 0)")
      assert {:error, %Color.ParseError{}} = CSS.parse("hsl(calc(50%) 50% 50%)")
    end

    test "no operation on extreme values raises" do
      # The two largest floats.
      <<largest::float>> = <<0x7FEFFFFFFFFFFFFF::64>>
      <<below::float>> = <<0x7FEFFFFFFFFFFFFE::64>>

      values =
        for magnitude <-
              [largest, below, 1.35e154, 1.0e15, 1.0] ++
                [1.0000000000000002, 0.9999999999999999, 2.2e-308, 5.0e-324, 0.0],
            sign <- [1, -1] do
          {:num, magnitude * sign}
        end

      constants = [{:ident, "infinity"}, {:neg, {:ident, "infinity"}}, {:ident, "nan"}]
      operands = values ++ constants

      for lhs <- operands, rhs <- operands, operator <- [:+, :-, :*, :/] do
        assert {:ok, value} = Color.CSS.Calc.evaluate({:op, operator, lhs, rhs}, %{})
        assert is_float(value)
      end
    end
  end

  describe "percentage channels" do
    # Each hex is what Chrome 156 renders for the same CSS.
    test "are of the reference range CSS gives the channel" do
      for {css, hex} <- [
            {"lab(50 50% 0)", "#d13a7a"},
            {"lab(50% 50% -50%)", "#b043e4"},
            {"lab(50 calc(25% * 2) 0)", "#d13a7a"},
            {"lab(from red l 50% b)", "#e94400"},
            {"lch(50 50% 30)", "#db323c"},
            {"lch(50% 100% 270)", "#0087ff"},
            {"lch(50 -20% 30)", "#777777"},
            {"oklab(0.5 25% 0)", "#904961"},
            {"oklab(50% -100% 100%)", "#008c00"},
            {"oklch(0.5 25% 30)", "#944b40"},
            {"oklch(50% 100% 30)", "#fd0000"},
            {"oklch(0.5 calc(25%) 30)", "#944b40"},
            {"oklch(from red l 25% h)", "#bd7065"},
            {"color(srgb 50% 0.5 100%)", "#8080ff"},
            {"color(srgb calc(50%) 0 0)", "#800000"},
            {"color(srgb-linear 50% 50% 50%)", "#bcbcbc"},
            {"color(a98-rgb 50% 0% 0%)", "#960000"},
            {"color(prophoto-rgb 50% 20% 20%)", "#c00741"},
            {"color(xyz 50% 50% 50%)", "#ccb7b4"},
            {"color(xyz-d50 50% 50% 50%)", "#beb9cf"},
            {"color(xyz-d65 20% 40% 10%)", "#00c535"},
            {"color(from red srgb r 50% b)", "#ff8000"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end
    end

    test "equal the number they stand for" do
      for {percentage, number} <- [
            {"lab(50 40% -80%)", "lab(50 50 -100)"},
            {"lch(50 50% 30)", "lch(50 75 30)"},
            {"oklab(0.5 50% -25%)", "oklab(0.5 0.2 -0.1)"},
            {"oklch(0.5 50% 30)", "oklch(0.5 0.2 30)"},
            {"color(display-p3 50% 25% 100%)", "color(display-p3 0.5 0.25 1)"},
            {"color(rec2020 50% 25% 100%)", "color(rec2020 0.5 0.25 1)"}
          ] do
        assert CSS.parse(percentage) == CSS.parse(number), percentage
      end
    end
  end

  describe "an angle that is not a hue" do
    # Chrome 156 rejects each of these.
    test "is an error" do
      for css <- [
            "rgb(1deg 2 3)",
            "rgb(1 2rad 3)",
            "rgb(1 2 3turn)",
            "rgb(1 2 3 / 1deg)",
            "rgb(calc(30deg) 0 0)",
            "lab(50deg 0 0)",
            "lab(50 1deg 0)",
            "lch(50 1deg 30)",
            "oklab(0.5 0 1deg)",
            "oklch(0.5 1deg 30)",
            "color(srgb 1deg 0 0)",
            "color(xyz 1deg 0 0)",
            "hwb(30 10deg 20)",
            "device-cmyk(0deg 0 0 1)"
          ] do
        assert {:error, %Color.ParseError{}} = CSS.parse(css), css
      end
    end
  end

  describe "number notation" do
    # Each hex is what Chrome 156 renders for the same CSS.
    test "reads exponents, bare fractions and units in any case" do
      for {css, hex} <- [
            {"rgb(1e2 0 0)", "#640000"},
            {"rgb(calc(1e2) 0 0)", "#640000"},
            {"rgb(calc(1E+2) 0 0)", "#640000"},
            {"rgb(calc(1000e-1) 0 0)", "#640000"},
            {"rgb(calc(1e1%) 0 0)", "#1a0000"},
            {"rgb(calc(1e2 + 1e1) 0 0)", "#6e0000"},
            {"rgb(calc(2 * e) 0 0)", "#050000"},
            {"rgb(+.5e2 0 0)", "#320000"},
            {"rgb(calc(.5 * 100) 0 0)", "#320000"},
            {"rgb(-.5 0 0)", "#000000"},
            {"rgb(255 0 0 / .5)", "#ff000080"},
            {"hsl(.5turn 50% 50%)", "#40bfbf"},
            {"hsl(30DEG 50% 50%)", "#bf8040"},
            {"hsl(30 .5e2% 50%)", "#bf8040"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end
    end

    test "a number with no digits after its point or exponent is an error" do
      for css <- ["rgb(5. 0 0)", "rgb(calc(5.) 0 0)", "rgb(calc(1e) 0 0)", "rgb(. 0 0)"] do
        assert {:error, %Color.ParseError{}} = CSS.parse(css), css
      end
    end

    test "a number outside the range of a float is clamped" do
      digits = String.duplicate("9", 400)

      for css <-
            ["rgb(1e400 0 0)", "rgb(#{digits} 0 0)", "rgb(#{digits}% 0 0)"] ++
              ["rgb(calc(1e400) 0 0)", "rgb(calc(#{digits}) 0 0)"] do
        assert Color.to_hex(css) == {:ok, "#ff0000"}, css
      end

      assert Color.to_hex("rgb(-1e400 0 0)") == {:ok, "#000000"}
      assert Color.to_hex("rgb(1e-400 0 0)") == {:ok, "#000000"}
      assert Color.to_hex("rgb(0e400 0 0)") == {:ok, "#000000"}

      for unit <- ["", "deg", "rad", "grad", "turn"], number <- ["1e308", "-1e400", digits] do
        assert Color.to_hex("hsl(#{number}#{unit} 50 50)") == {:ok, "#bf4040"}
        assert Color.to_hex("hsl(calc(#{number}#{unit}) 50 50)") == {:ok, "#bf4040"}
      end
    end
  end

  describe "the alpha of a relative color" do
    @relative [
      {"rgb(from", "r g b"},
      {"rgba(from", "r g b"},
      {"hsl(from", "h s l"},
      {"hsla(from", "h s l"},
      {"hwb(from", "h w b"},
      {"lab(from", "l a b"},
      {"lch(from", "l c h"},
      {"oklab(from", "l a b"},
      {"oklch(from", "l c h"}
    ]

    @relative_color [
      {"srgb", "r g b"},
      {"srgb-linear", "r g b"},
      {"display-p3", "r g b"},
      {"a98-rgb", "r g b"},
      {"prophoto-rgb", "r g b"},
      {"rec2020", "r g b"},
      {"xyz", "x y z"},
      {"xyz-d50", "x y z"},
      {"xyz-d65", "x y z"}
    ]

    # Every relative form of `source`, with `alpha` appended to each.
    defp relative_forms(source, alpha) do
      functions =
        for {function, channels} <- @relative do
          "#{function} #{source} #{channels}#{alpha})"
        end

      spaces =
        for {space, channels} <- @relative_color do
          "color(from #{source} #{space} #{channels}#{alpha})"
        end

      functions ++ spaces
    end

    test "is the source color's when it is not given" do
      for css <- relative_forms("rgb(255 0 0 / 0.5)", "") do
        assert Color.to_hex(css) == {:ok, "#ff000080"}, css
      end

      for css <- relative_forms("transparent", "") do
        assert Color.to_hex(css) == {:ok, "#00000000"}, css
      end
    end

    test "is the one given when there is one" do
      for css <- relative_forms("rgb(255 0 0 / 0.5)", " / 1") do
        assert Color.to_hex(css) == {:ok, "#ff0000"}, css
      end

      for css <- relative_forms("rgb(255 0 0 / 0.5)", " / calc(alpha / 2)") do
        assert Color.to_hex(css) == {:ok, "#ff000040"}, css
      end
    end

    test "is nil when the source color is opaque" do
      for source <- ["red", "rgb(255 0 0 / 1)", "rgb(255 0 0 / 2)"],
          css <- relative_forms(source, "") do
        assert {:ok, %{alpha: nil}} = CSS.parse(css), css
      end
    end

    test "passes through nested colors and color-mix()" do
      source = "rgb(from rgb(255 0 0 / 0.5) r g b)"

      assert Color.to_hex("oklch(from #{source} l c h)") == {:ok, "#ff000080"}

      assert Color.to_hex("rgb(from color-mix(in srgb, red 20%, red 30%) r g b)") ==
               {:ok, "#ff000080"}

      assert Color.to_hex("color-mix(in srgb, #{source}, #{source})") == {:ok, "#ff000080"}
    end
  end

  describe "a number with a million digits" do
    # Converting this many digits to an integer raises SystemLimitError.
    @digits String.duplicate("9", 1_400_000)

    test "in its exponent is clamped like any other that is out of range" do
      for {css, hex} <- [
            {"rgb(1e#{@digits} 0 0)", "#ff0000"},
            {"rgb(1e+#{@digits} 0 0)", "#ff0000"},
            {"rgb(1e-#{@digits} 0 0)", "#000000"},
            {"rgb(0e#{@digits} 0 0)", "#000000"},
            {"rgb(1e#{@digits}% 0 0)", "#ff0000"},
            {"rgb(calc(1e#{@digits}) 0 0)", "#ff0000"},
            {"rgb(calc(1e-#{@digits} + 5) 0 0)", "#050000"},
            {"rgb(255 0 0 / 1e-#{@digits})", "#ff000000"},
            {"hsl(1e#{@digits}turn 50 50)", "#bf4040"},
            {"rgb(from rgb(1e#{@digits} 0 0) r g b)", "#ff0000"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, String.slice(css, 0, 20)
      end
    end

    test "in its integer or fraction is read" do
      assert Color.to_hex("rgb(#{@digits} 0 0)") == {:ok, "#ff0000"}
      assert Color.to_hex("rgb(0.#{@digits} 0 0)") == {:ok, "#010000"}
    end

    test "that an exponent of opposite sign offsets is read exactly" do
      zeros = String.duplicate("0", 1000)

      assert {:ok, [{:number, 1.0}]} = Color.CSS.Tokenizer.tokenize("1#{zeros}e-1000")
      assert {:ok, [{:number, 1.0}]} = Color.CSS.Tokenizer.tokenize("0.#{zeros}1e1001")
      assert {:ok, [{:number, 100.0}]} = Color.CSS.Tokenizer.tokenize("1e#{zeros}2")
    end
  end

  describe "nested calc() and angles in calc()" do
    # Each hex is what Chrome 156 renders for the same CSS.
    test "evaluate as browsers do" do
      for {css, hex} <- [
            {"rgb(calc(calc(50)) 0 0)", "#320000"},
            {"rgb(calc(2 * calc(50 + 10)) 0 0)", "#780000"},
            {"rgb(calc((CALC(50) + 1) * 2) 0 0)", "#660000"},
            {"rgb(calc(1 / calc(-5 * 0)) 0 0)", "#000000"},
            {"rgb(calc(calc(50%) * 2) 0 0)", "#ff0000"},
            {"hsl(calc(30deg + 10deg) 50% 50%)", "#bf9540"},
            {"hsl(calc(2 * 30deg) 50% 50%)", "#bfbf40"},
            {"hsl(calc(30deg / 2) 50% 50%)", "#bf6040"},
            {"hsl(calc(0.25turn + 10deg), 50%, 50%)", "#6abf40"},
            {"hsl(calc(infinity * 1deg) 50% 50%)", "#bf4040"},
            {"hwb(calc(30deg) 10% 20%)", "#cc731a"},
            {"lch(50 20 calc(30deg))", "#976c67"},
            {"oklch(0.5 0.1 calc(30deg))", "#944b40"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end
    end

    # Chrome 156 rejects each of these.
    test "a combination of types that CSS does not define is an error" do
      for css <- [
            "rgb(calc(50% + 1) 0 0)",
            "rgb(calc(1 - 50%) 0 0)",
            "rgb(calc(50% * 50%) 0 0)",
            "rgb(calc(1 / 50%) 0 0)",
            "rgb(calc((50% + 1) * 2) 0 0)",
            "rgb(calc((50% + 1) / (50% + 1)) 0 0)",
            "rgb(255 0 0 / calc(50% + 0.1))",
            "hsl(from red h calc(s - 50%) l)",
            "oklch(from teal calc(l + 10%) c h)",
            "rgb(calc(50% + 1), 0, 0)",
            "hsl(calc(30deg + 10%) 50% 50%)"
          ] do
        assert {:error, %Color.ParseError{}} = CSS.parse(css), css
      end

      assert {:error, %Color.ParseError{function: "calc", reason: reason}} =
               CSS.parse("oklch(from teal calc(l + 10%) c h)")

      assert reason =~ "cannot be combined"
    end

    # Each hex is what Chrome 156 renders for the same CSS.
    test "a combination of types that CSS defines is evaluated" do
      for {css, hex} <- [
            {"rgb(calc(50% + 10%) 0 0)", "#990000"},
            {"rgb(calc(50% / 50%) 0 0)", "#010000"},
            {"hsl(from red h calc(s * 50%) l)", "#ff0000"}
          ] do
        assert Color.to_hex(css) == {:ok, hex}, css
      end
    end

    test "an incomplete calc(), or an angle added to a number, is an error" do
      for css <- [
            "rgb(calc(calc()) 0 0)",
            "rgb(calc(calc (50)) 0 0)",
            "hsl(calc(30deg + 10) 50% 50%)",
            "hsl(calc(30deg * 30deg) 50% 50%)",
            "hsl(from red calc(h + 30deg) s l)"
          ] do
        assert {:error, %Color.ParseError{}} = CSS.parse(css), css
      end
    end
  end
end
