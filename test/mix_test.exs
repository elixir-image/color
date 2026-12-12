defmodule Color.MixTest do
  use ExUnit.Case, async: true

  describe "mix/4 with achromatic colors" do
    test "a gray takes the other color's hue in every polar space" do
      for space <- [Color.Oklch, Color.LCHab, Color.LCHuv, Color.HSLuv, Color.HPLuv] do
        {:ok, blue} = Color.convert("blue", space)
        {:ok, mixed} = Color.Mix.mix("white", "blue", 0.5, in: space)
        {:ok, mixed} = Color.convert(mixed, space)
        assert_in_delta mixed.h, blue.h, 0.5, inspect(space)
      end

      for space <- [Color.HSL, Color.HSV] do
        {:ok, mixed} = Color.Mix.mix("#808080", "blue", 0.5, in: space)
        {:ok, mixed} = Color.convert(mixed, space)
        assert_in_delta mixed.h, 240 / 360, 1.0e-6, inspect(space)
      end
    end

    test "mixing white and blue in Oklch keeps blue's hue" do
      {:ok, blue} = Color.convert("blue", Color.Oklch)

      {:ok, colors} = Color.Mix.gradient("white", "blue", 5, in: Color.Oklch)

      for color <- Enum.slice(colors, 1..3) do
        {:ok, oklch} = Color.convert(color, Color.Oklch)
        assert_in_delta oklch.h, blue.h, 0.01
      end
    end

    test "two grays mix to a gray" do
      {:ok, mixed} = Color.Mix.mix("white", "black", 0.5, in: Color.Oklch)
      {:ok, hex} = Color.to_hex(mixed)
      <<"#", r::binary-size(2), g::binary-size(2), b::binary-size(2)>> = hex
      assert r == g and g == b
    end
  end

  describe "mix/4 with alpha" do
    test "components are premultiplied by alpha" do
      transparent_red = %Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.0}
      {:ok, mixed} = Color.Mix.mix(transparent_red, "blue", 0.5, in: Color.SRGB)
      assert {mixed.r, mixed.g, mixed.b} == {0.0, 0.0, 1.0}
      assert mixed.alpha == 0.5
    end

    test "the more opaque color weighs more" do
      faint_red = %Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.2}
      solid_blue = %Color.SRGB{r: 0.0, g: 0.0, b: 1.0, alpha: 0.8}
      {:ok, mixed} = Color.Mix.mix(faint_red, solid_blue, 0.5, in: Color.SRGB)
      assert_in_delta mixed.r, 0.2, 1.0e-9
      assert_in_delta mixed.b, 0.8, 1.0e-9
      assert_in_delta mixed.alpha, 0.5, 1.0e-9
    end

    test "opaque colors keep a nil alpha" do
      {:ok, mixed} = Color.Mix.mix("red", "blue", 0.5, in: Color.SRGB)
      assert is_nil(mixed.alpha)
    end

    test "two fully transparent colors still mix their components" do
      a = %Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.0}
      b = %Color.SRGB{r: 0.0, g: 0.0, b: 1.0, alpha: 0.0}
      {:ok, mixed} = Color.Mix.mix(a, b, 0.5, in: Color.SRGB)
      assert {mixed.r, mixed.b, mixed.alpha} == {0.5, 0.5, 0.0}
    end
  end

  describe "mix/4 with white-relative spaces" do
    test "colors with different whites are mixed at one white" do
      d50_gray = %Color.Lab{l: 50.0, a: 0.0, b: 0.0, illuminant: :D50}
      {:ok, gray_hex} = Color.to_hex(d50_gray)

      for space <- [Color.Lab, Color.LCHab, Color.Luv, Color.LCHuv, Color.XYZ] do
        {:ok, mixed} = Color.Mix.mix(d50_gray, gray_hex, 0.5, in: space)
        assert Color.to_hex(mixed) == {:ok, gray_hex}, inspect(space)
      end
    end
  end
end
