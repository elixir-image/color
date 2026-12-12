defmodule Color.DesignTokensTest do
  use ExUnit.Case, async: true

  doctest Color.DesignTokens

  alias Color.DesignTokens
  alias Color.DesignTokensDecodeError

  describe "encode/2 — per-space" do
    test "sRGB" do
      {:ok, srgb} = Color.new("#3b82f6")
      token = DesignTokens.encode(srgb)

      assert token["colorSpace"] == "srgb"
      assert [r, g, b] = token["components"]
      assert_in_delta r, 0.2314, 1.0e-3
      assert_in_delta g, 0.5098, 1.0e-3
      assert_in_delta b, 0.9647, 1.0e-3
      assert token["hex"] == "#3b82f6"
    end

    test "Oklch via :space option" do
      token = DesignTokens.encode("#3b82f6", space: Color.Oklch)

      assert token["colorSpace"] == "oklch"
      assert [l, c, h] = token["components"]
      assert_in_delta l, 0.623, 1.0e-2
      assert_in_delta c, 0.188, 1.0e-2
      assert_in_delta h, 259.82, 1.0
    end

    test "Lab" do
      token = DesignTokens.encode("#3b82f6", space: Color.Lab)
      assert token["colorSpace"] == "lab"
      assert length(token["components"]) == 3
    end

    test "LCHab" do
      token = DesignTokens.encode("#3b82f6", space: Color.LCHab)
      assert token["colorSpace"] == "lch"
    end

    test "Oklab" do
      token = DesignTokens.encode("#3b82f6", space: Color.Oklab)
      assert token["colorSpace"] == "oklab"
    end

    test "HSL" do
      token = DesignTokens.encode("#3b82f6", space: Color.HSL)
      assert token["colorSpace"] == "hsl"
    end

    test "AdobeRGB" do
      token = DesignTokens.encode("#3b82f6", space: Color.AdobeRGB)
      assert token["colorSpace"] == "a98-rgb"
    end

    test "XYZ D65 (default)" do
      token = DesignTokens.encode("#3b82f6", space: Color.XYZ)
      assert token["colorSpace"] == "xyz-d65"
    end

    test "XYZ D50" do
      xyz_d50 = %Color.XYZ{x: 0.4, y: 0.4, z: 0.3, illuminant: :D50, observer_angle: 2}
      token = DesignTokens.encode(xyz_d50)
      assert token["colorSpace"] == "xyz-d50"
    end

    test "Display P3 via Color.RGB writes gamma-encoded components" do
      rgb = %Color.RGB{r: 0.21404114048223255, g: 0.0, b: 1.0, working_space: :P3_D65}
      token = DesignTokens.encode(rgb)
      assert token["colorSpace"] == "display-p3"
      assert token["components"] == [0.5, 0.0, 1.0]
    end

    test "Rec2020 via Color.RGB writes gamma-encoded components" do
      rgb = %Color.RGB{r: 1.0, g: 0.0, b: 0.0, working_space: :Rec2020}
      token = DesignTokens.encode(rgb)
      assert token["colorSpace"] == "rec2020"
      assert token["components"] == [1.0, 0.0, 0.0]
      assert {:ok, decoded} = DesignTokens.decode(token)
      assert decoded == %{rgb | alpha: nil}
    end

    test "ProPhoto via Color.RGB writes gamma-encoded components" do
      rgb = %Color.RGB{r: 0.5, g: 0.2, b: 0.8, working_space: :ProPhoto}
      token = DesignTokens.encode(rgb)
      assert token["colorSpace"] == "prophoto-rgb"
      assert token["components"] == [0.680395, 0.408962, 0.883408]
    end

    test "linear Adobe RGB is written as encoded a98-rgb" do
      rgb = %Color.RGB{r: 0.21775552814439456, g: 0.0, b: 1.0, working_space: :Adobe}
      token = DesignTokens.encode(rgb)
      assert token["colorSpace"] == "a98-rgb"
      assert token["components"] == [0.5, 0.0, 1.0]
    end

    test "a working space DTCG cannot name is written as xyz-d65" do
      rgb = %Color.RGB{r: 1.0, g: 1.0, b: 1.0, working_space: :Rec709}
      token = DesignTokens.encode(rgb)
      assert token["colorSpace"] == "xyz-d65"
      assert token["hex"] == "#ffffff"
    end

    test "Color.Rec2020 is written as rec2020" do
      token = DesignTokens.encode(%Color.Rec2020{r: 1.0, g: 0.0, b: 0.0})
      assert token["colorSpace"] == "rec2020"
      assert token["components"] == [1.0, 0.0, 0.0]
    end

    test "HSL takes the hue in degrees and percentages as 0..100" do
      token = DesignTokens.encode("#00ff00", space: Color.HSL)
      assert token["components"] == [120.0, 100.0, 50.0]
    end

    test "HSV is written as hwb" do
      token = DesignTokens.encode(%Color.HSV{h: 330 / 360, s: 0.5, v: 0.8})
      assert token["colorSpace"] == "hwb"
      assert token["components"] == [330.0, 40.0, 20.0]
      assert {:ok, %Color.HSV{} = hsv} = DesignTokens.decode(token)
      assert_in_delta hsv.s, 0.5, 1.0e-9
      assert_in_delta hsv.v, 0.8, 1.0e-9
    end

    test "Lab and LCHab are written relative to D50" do
      d50 = %Color.Lab{l: 50.0, a: 40.0, b: 30.0, illuminant: :D50}
      assert DesignTokens.encode(d50)["components"] == [50.0, 40.0, 30.0]

      d65 = %Color.Lab{l: 50.0, a: 40.0, b: 30.0, illuminant: :D65}
      assert {:ok, back} = DesignTokens.decode(DesignTokens.encode(d65))
      assert back.illuminant == :D50
      assert Color.to_hex(back) == Color.to_hex(d65)

      lch = %Color.LCHab{l: 50.0, c: 40.0, h: 30.0, illuminant: :D65}
      assert {:ok, back} = DesignTokens.decode(DesignTokens.encode(lch))
      assert Color.to_hex(back) == Color.to_hex(lch)
    end

    test "XYZ with a white other than D50 or D65 is adapted to D65" do
      xyz = %Color.XYZ{x: 0.5, y: 0.5, z: 0.5, illuminant: :A, observer_angle: 2}
      token = DesignTokens.encode(xyz)
      assert token["colorSpace"] == "xyz-d65"
      assert {:ok, back} = DesignTokens.decode(token)
      assert Color.to_hex(back) == Color.to_hex(xyz)
    end

    test "hex is six digits even when the color has alpha" do
      token = DesignTokens.encode("#3b82f680")
      assert token["hex"] == "#3b82f6"
      assert token["alpha"] == 0.501961
    end

    test "alpha is preserved" do
      {:ok, srgb} = Color.new([1.0, 0.5, 0.2, 0.5])
      token = DesignTokens.encode(srgb)
      assert token["alpha"] == 0.5
    end

    test "hex fallback is always present" do
      for space <- [Color.Oklch, Color.Oklab, Color.Lab, Color.LCHab, Color.HSL] do
        token = DesignTokens.encode("#3b82f6", space: space)
        assert token["hex"] == "#3b82f6", "hex missing for #{inspect(space)}"
      end
    end

    test "encode_token wraps with $type + $value" do
      token = DesignTokens.encode_token("#3b82f6")
      assert token["$type"] == "color"
      assert %{"colorSpace" => "srgb"} = token["$value"]
    end
  end

  describe "decode/1 — per-space" do
    test "sRGB $value map" do
      {:ok, srgb} =
        DesignTokens.decode(%{"colorSpace" => "srgb", "components" => [0.23, 0.51, 0.96]})

      assert %Color.SRGB{r: 0.23, g: 0.51, b: 0.96, alpha: nil} = srgb
    end

    test "full token with $type/$value" do
      token = %{
        "$type" => "color",
        "$value" => %{"colorSpace" => "oklch", "components" => [0.63, 0.19, 260]}
      }

      {:ok, oklch} = DesignTokens.decode(token)
      assert %Color.Oklch{} = oklch
      assert oklch.l == 0.63
    end

    test "accepts alpha" do
      {:ok, srgb} =
        DesignTokens.decode(%{
          "colorSpace" => "srgb",
          "components" => [1, 0, 0],
          "alpha" => 0.5
        })

      assert srgb.alpha == 0.5
    end

    test "hex-only fallback" do
      {:ok, srgb} = DesignTokens.decode(%{"hex" => "#3b82f6"})
      assert Color.to_hex!(srgb) == "#3b82f6"
    end

    test "all DTCG colour spaces" do
      cases = [
        {"srgb", [0.2, 0.5, 0.9], Color.SRGB},
        {"srgb-linear", [0.2, 0.5, 0.9], Color.RGB},
        {"hsl", [200, 50, 50], Color.HSL},
        {"hwb", [200, 20, 30], Color.HSV},
        {"lab", [50, 10, -20], Color.Lab},
        {"lch", [50, 30, 180], Color.LCHab},
        {"oklab", [0.6, 0.02, -0.15], Color.Oklab},
        {"oklch", [0.6, 0.15, 240], Color.Oklch},
        {"display-p3", [0.5, 0.2, 0.8], Color.RGB},
        {"rec2020", [0.5, 0.2, 0.8], Color.RGB},
        {"prophoto-rgb", [0.5, 0.2, 0.8], Color.RGB},
        {"a98-rgb", [0.5, 0.2, 0.8], Color.AdobeRGB},
        {"xyz-d65", [0.4, 0.4, 0.5], Color.XYZ},
        {"xyz-d50", [0.4, 0.4, 0.5], Color.XYZ},
        {"xyz", [0.4, 0.4, 0.5], Color.XYZ}
      ]

      for {space, components, expected_module} <- cases do
        {:ok, struct} =
          DesignTokens.decode(%{"colorSpace" => space, "components" => components})

        assert struct.__struct__ == expected_module,
               "decoded #{inspect(space)} → got #{inspect(struct.__struct__)} expected #{inspect(expected_module)}"
      end
    end
  end

  describe "decode/1 — component ranges and white points" do
    test "display-p3, rec2020 and prophoto-rgb components are gamma-encoded" do
      for {space, hex} <- [
            {"display-p3", "#808080"},
            {"rec2020", "#787878"},
            {"prophoto-rgb", "#929292"}
          ] do
        value = %{"colorSpace" => space, "components" => [0.5, 0.5, 0.5]}
        assert {:ok, color} = DesignTokens.decode(value)
        assert Color.to_hex(color) == {:ok, hex}, space
      end
    end

    test "display-p3 decodes to the :P3_D65 working space" do
      value = %{"colorSpace" => "display-p3", "components" => [1, 0, 0]}
      assert {:ok, %Color.RGB{working_space: :P3_D65} = color} = DesignTokens.decode(value)
      assert {:ok, _hex} = Color.to_hex(color)
    end

    test "hsl and hwb take the hue in degrees and percentages as 0..100" do
      assert {:ok, color} =
               DesignTokens.decode(%{"colorSpace" => "hsl", "components" => [120, 100, 50]})

      assert Color.to_hex(color) == {:ok, "#00ff00"}

      assert {:ok, color} =
               DesignTokens.decode(%{"colorSpace" => "hwb", "components" => [330, 0, 0]})

      assert Color.to_hex(color) == {:ok, "#ff0080"}

      assert {:ok, color} =
               DesignTokens.decode(%{"colorSpace" => "hwb", "components" => [0, 60, 60]})

      assert Color.to_hex(color) == {:ok, "#808080"}
    end

    test "lab and lch are relative to D50" do
      value = %{"colorSpace" => "lab", "components" => [54.29, 80.8, 69.9]}
      assert {:ok, %Color.Lab{illuminant: :D50} = color} = DesignTokens.decode(value)
      assert Color.to_hex(color) == {:ok, "#ff0000"}
    end

    test "a none component is read as zero" do
      value = %{"colorSpace" => "hsl", "components" => ["none", 0, 100]}
      assert {:ok, color} = DesignTokens.decode(value)
      assert Color.to_hex(color) == {:ok, "#ffffff"}
    end
  end

  describe "decode/1 — errors" do
    test "unknown colour space" do
      assert {:error, %DesignTokensDecodeError{reason: :unknown_color_space}} =
               DesignTokens.decode(%{"colorSpace" => "fake", "components" => [0, 0, 0]})
    end

    test "a component that is not a number or none" do
      for components <- [["x", 0, 0], [nil, 0, 0], [[1], 0, 0], [%{}, 0, 0]] do
        value = %{"colorSpace" => "srgb", "components" => components}

        assert {:error, %Color.DesignTokensDecodeError{reason: :bad_components}} =
                 DesignTokens.decode(value)
      end
    end

    test "the wrong number of components" do
      for components <- [[], [1, 0], [1, 0, 0, 0]] do
        value = %{"colorSpace" => "lab", "components" => components}

        assert {:error, %Color.DesignTokensDecodeError{reason: :bad_components}} =
                 DesignTokens.decode(value)
      end
    end

    test "alias string" do
      assert {:error, %DesignTokensDecodeError{reason: :alias_not_resolved}} =
               DesignTokens.decode("{palette.blue.500}")
    end

    test "wrong $type" do
      assert {:error, %DesignTokensDecodeError{reason: :not_a_color_token}} =
               DesignTokens.decode(%{"$type" => "dimension", "$value" => "16px"})
    end

    test "missing components" do
      assert {:error, %DesignTokensDecodeError{reason: :missing_field}} =
               DesignTokens.decode(%{"colorSpace" => "srgb"})
    end

    test "invalid alpha" do
      assert {:error, %DesignTokensDecodeError{reason: :bad_alpha}} =
               DesignTokens.decode(%{
                 "colorSpace" => "srgb",
                 "components" => [1, 0, 0],
                 "alpha" => 2.0
               })
    end

    test "a component too large to convert" do
      for space <- ["srgb", "display-p3", "lab", "oklch", "hsl", "hwb", "xyz-d65"],
          component <- [Integer.pow(10, 400), -Integer.pow(10, 400), 1.0e16, -1.0e308] do
        token = %{"colorSpace" => space, "components" => [component, 0, 0]}

        assert {:error, %DesignTokensDecodeError{reason: :bad_components}} =
                 DesignTokens.decode(token)
      end
    end

    test "bad hex-only fallback" do
      assert {:error, %DesignTokensDecodeError{reason: :bad_hex}} =
               DesignTokens.decode(%{"hex" => "not-a-hex"})
    end

    test "non-map input" do
      assert {:error, %DesignTokensDecodeError{reason: :not_a_color_token}} =
               DesignTokens.decode(123)
    end

    test "decode! raises" do
      assert_raise DesignTokensDecodeError, fn ->
        DesignTokens.decode!(%{"colorSpace" => "nope", "components" => [0, 0, 0]})
      end
    end
  end

  describe "round-trip" do
    test "srgb → decode → re-encode preserves hex" do
      original = %{"colorSpace" => "srgb", "components" => [0.231, 0.509, 0.965]}
      {:ok, struct} = DesignTokens.decode(original)
      re_encoded = DesignTokens.encode(struct)

      assert re_encoded["components"] == [0.231, 0.509, 0.965]
      assert re_encoded["hex"] == Color.to_hex!(struct)
    end

    test "oklch round-trip" do
      original = %{"colorSpace" => "oklch", "components" => [0.63, 0.19, 260.0]}
      {:ok, struct} = DesignTokens.decode(original)
      re_encoded = DesignTokens.encode(struct)

      assert re_encoded["colorSpace"] == "oklch"
      assert_in_delta Enum.at(re_encoded["components"], 0), 0.63, 1.0e-6
      assert_in_delta Enum.at(re_encoded["components"], 1), 0.19, 1.0e-6
      assert_in_delta Enum.at(re_encoded["components"], 2), 260.0, 1.0e-6
    end

    test "alpha survives round-trip" do
      original = %{"colorSpace" => "srgb", "components" => [1, 0, 0], "alpha" => 0.5}
      {:ok, struct} = DesignTokens.decode(original)
      re_encoded = DesignTokens.encode(struct)

      assert re_encoded["alpha"] == 0.5
    end
  end
end
