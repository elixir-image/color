defmodule ColorTest do
  use ExUnit.Case

  doctest Color
  doctest Color.Behaviour
  doctest Color.ChromaticAdaptation
  doctest Color.Conversion.Lindbloom
  doctest Color.HSLuv.Gamut
  doctest Color.Spectral.Tables
  doctest Color.Tristimulus
  doctest Color.Lab
  doctest Color.LCHab
  doctest Color.Luv
  doctest Color.LCHuv
  doctest Color.Oklab
  doctest Color.Oklch
  doctest Color.Conversion.Oklab
  doctest Color.XyY
  doctest Color.XYZ
  doctest Color.SRGB
  doctest Color.AdobeRGB
  doctest Color.AppleRGB
  doctest Color.Rec2020
  doctest Color.RGB
  doctest Color.HSL
  doctest Color.HSV
  doctest Color.RGB.WorkingSpace
  doctest Color.Distance
  doctest Color.CMYK
  doctest Color.HSLuv
  doctest Color.HPLuv
  doctest Color.YCbCr
  doctest Color.JzAzBz
  doctest Color.ICtCp
  doctest Color.IPT
  doctest Color.CAM16UCS
  doctest Color.CSS.Names
  doctest Color.ANSI
  doctest Color.Contrast
  doctest Color.Spectral
  doctest Color.Mix
  doctest Color.Gamut
  doctest Color.Harmony
  doctest Color.Temperature
  doctest Color.CSS
  doctest Color.CSS.Tokenizer
  doctest Color.CSS.Calc
  doctest Color.Blend

  if Version.match?(System.version(), ">= 1.15.0") do
    doctest Color.Sigil

    describe "~COLOR sigil" do
      import Color.Sigil

      test "hex literal" do
        assert ~COLOR[#ff0000] == %Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: nil}
      end

      test "css named color" do
        assert ~COLOR[rebeccapurple] ==
                 %Color.SRGB{r: 102 / 255, g: 51 / 255, b: 153 / 255, alpha: nil}
      end

      test "unit-range sRGB" do
        assert ~COLOR[1.0, 0.5, 0.0]r == %Color.SRGB{r: 1.0, g: 0.5, b: 0.0, alpha: nil}
      end

      test "byte-range sRGB" do
        byte = ~COLOR[255, 128, 0]b
        assert byte.r == 1.0
        assert_in_delta byte.g, 0.502, 1.0e-3
        assert byte.b == 0.0
      end

      test "Lab, Oklab, XYZ, HSL, HSV, CMYK" do
        assert %Color.Lab{l: 53.24, a: 80.09} = ~COLOR[53.24, 80.09, 67.20]l
        assert %Color.Oklab{l: 0.63} = ~COLOR[0.63, 0.22, 0.13]o
        assert %Color.XYZ{y: 1.0, illuminant: :D65} = ~COLOR[0.95, 1.0, 1.08]x
        assert %Color.HSL{h: 0.5} = ~COLOR[0.5, 1.0, 0.5]h
        assert %Color.HSV{v: 1.0} = ~COLOR[0.5, 1.0, 1.0]v
        assert %Color.CMYK{k: +0.0} = ~COLOR[0.0, 0.5, 1.0, 0.0]k
      end
    end
  end

  describe "any-to-any dispatch" do
    @srgb %Color.SRGB{r: 0.7, g: 0.5, b: 0.3, alpha: 1.0}

    @targets [
      Color.XYZ,
      Color.XyY,
      Color.Lab,
      Color.LCHab,
      Color.Luv,
      Color.LCHuv,
      Color.Oklab,
      Color.Oklch,
      Color.HSLuv,
      Color.HPLuv,
      Color.CMYK,
      Color.YCbCr,
      Color.JzAzBz,
      Color.ICtCp,
      Color.IPT,
      Color.CAM16UCS,
      Color.SRGB,
      Color.AdobeRGB,
      Color.AppleRGB,
      Color.Rec2020,
      Color.HSL,
      Color.HSV
    ]

    test "round-trip sRGB -> target -> sRGB is identity for every target" do
      for target <- @targets do
        delta =
          cond do
            # Oklab / Oklch / JzAzBz / ICtCp / IPT / CAM16 all involve
            # published matrices rounded to ~10 decimals, or a
            # non-linearity that loses a few bits of precision.
            target in [
              Color.Oklab,
              Color.Oklch,
              Color.JzAzBz,
              Color.ICtCp,
              Color.IPT,
              Color.CAM16UCS
            ] ->
              1.0e-4

            # HSLuv / HPLuv round-trip through gamut calculations; also ~1e-6.
            target in [Color.HSLuv, Color.HPLuv] ->
              1.0e-6

            true ->
              1.0e-10
          end

        {:ok, converted} = Color.convert(@srgb, target)
        {:ok, back} = Color.convert(converted, Color.SRGB)

        assert_in_delta back.r, @srgb.r, delta, "#{inspect(target)} r channel"
        assert_in_delta back.g, @srgb.g, delta, "#{inspect(target)} g channel"
        assert_in_delta back.b, @srgb.b, delta, "#{inspect(target)} b channel"
      end
    end

    test "round-trip through linear Color.RGB (sRGB working space)" do
      {:ok, lin} = Color.convert(@srgb, Color.RGB, :SRGB)
      {:ok, back} = Color.convert(lin, Color.SRGB)
      assert_in_delta back.r, @srgb.r, 1.0e-10
      assert_in_delta back.g, @srgb.g, 1.0e-10
      assert_in_delta back.b, @srgb.b, 1.0e-10
    end

    test "Lab D50 round-trip preserves illuminant" do
      lab = %Color.Lab{l: 60.0, a: 20.0, b: -15.0, illuminant: :D50}
      {:ok, xyz} = Color.Lab.to_xyz(lab)
      assert xyz.illuminant == :D50
      {:ok, back} = Color.Lab.from_xyz(xyz)
      assert back.illuminant == :D50
      assert_in_delta back.l, 60.0, 1.0e-10
      assert_in_delta back.a, 20.0, 1.0e-10
      assert_in_delta back.b, -15.0, 1.0e-10
    end

    test "Color.RGB target without working space returns an error" do
      assert {:error, _} = Color.convert(@srgb, Color.RGB)
    end
  end

  describe "same-space conversion" do
    @same_space [
      %Color.SRGB{r: 0.5, g: 0.5, b: 0.5},
      %Color.SRGB{r: 0.2, g: 0.4, b: 0.6, alpha: 0.5},
      %Color.AdobeRGB{r: 0.3, g: 0.5, b: 0.7},
      %Color.AppleRGB{r: 0.3, g: 0.5, b: 0.7},
      %Color.Rec2020{r: 0.3, g: 0.5, b: 0.7},
      %Color.XYZ{x: 0.3, y: 0.4, z: 0.3, illuminant: :D50, observer_angle: 2},
      %Color.XyY{x: 0.31, y: 0.33, yY: 0.5, illuminant: :D50},
      %Color.Lab{l: 50.0, a: 20.0, b: -30.0, illuminant: :D50},
      %Color.LCHab{l: 50.0, c: 30.0, h: 200.0},
      %Color.Luv{l: 50.0, u: 20.0, v: -30.0},
      %Color.LCHuv{l: 50.0, c: 30.0, h: 200.0, illuminant: :D50},
      %Color.Oklab{l: 0.5, a: 0.05, b: -0.05},
      %Color.Oklch{l: 0.6, c: 0.0, h: 0.0},
      %Color.HSL{h: 0.3, s: 0.0, l: 0.5},
      %Color.HSV{h: 0.5, s: 0.5, v: 0.5},
      %Color.HSLuv{h: 200.0, s: 50.0, l: 50.0},
      %Color.HPLuv{h: 200.0, s: 50.0, l: 50.0},
      %Color.CMYK{c: 0.2, m: 0.2, y: 0.2, k: 0.0},
      %Color.YCbCr{y: 0.5, cb: 0.4, cr: 0.6, variant: :bt601},
      %Color.JzAzBz{jz: 0.1, az: 0.01, bz: -0.01},
      %Color.ICtCp{i: 0.4, ct: 0.01, cp: -0.01, transfer: :hlg},
      %Color.IPT{i: 0.5, p: 0.05, t: -0.05},
      %Color.CAM16UCS{j: 50.0, a: 5.0, b: -5.0}
    ]

    test "returns the color unchanged for every space, intent and bpc setting" do
      for color <- @same_space,
          intent <- [:relative_colorimetric, :absolute_colorimetric],
          bpc <- [false, true] do
        assert Color.convert(color, color.__struct__, intent: intent, bpc: bpc) == {:ok, color}
      end
    end

    test "convert/2 and convert_many/2 return the color unchanged" do
      for color <- @same_space do
        assert Color.convert(color, color.__struct__) == {:ok, color}
        assert Color.convert_many([color, color], color.__struct__) == {:ok, [color, color]}
      end
    end

    test "a mid gray stays exactly mid gray" do
      gray = %Color.SRGB{r: 0.5, g: 0.5, b: 0.5}
      assert {:ok, ^gray} = Color.convert(gray, Color.SRGB)
    end

    test "a hex string converted to Color.SRGB equals Color.new/1" do
      assert Color.convert("#808080", Color.SRGB) == Color.new("#808080")
    end

    test "linear RGB in the target working space is returned unchanged" do
      rgb = %Color.RGB{r: 0.3, g: 0.5, b: 0.7, working_space: :P3_D65}

      assert Color.convert(rgb, Color.RGB, :P3_D65) == {:ok, rgb}
      assert Color.convert(rgb, Color.RGB, working_space: :P3_D65) == {:ok, rgb}
      assert Color.convert(rgb, Color.RGB, :P3_D65, intent: :absolute_colorimetric) == {:ok, rgb}
      assert Color.convert_many([rgb], Color.RGB, :P3_D65) == {:ok, [rgb]}
    end

    test "linear RGB in another working space is still converted" do
      rgb = %Color.RGB{r: 0.3, g: 0.5, b: 0.7, working_space: :P3_D65}

      assert {:ok, %Color.RGB{working_space: :SRGB} = converted} =
               Color.convert(rgb, Color.RGB, :SRGB)

      refute converted.r == rgb.r
    end

    test "the perceptual intent still maps an out-of-gamut color into gamut" do
      color = %Color.SRGB{r: 1.2, g: -0.1, b: 0.5}

      assert {:ok, mapped} = Color.convert(color, Color.SRGB, intent: :perceptual)
      assert Color.Gamut.in_gamut?(mapped, :SRGB)
      refute mapped == color
    end

    test "an invalid working space is still an error" do
      rgb = %Color.RGB{r: 0.3, g: 0.5, b: 0.7, working_space: :Bogus}
      assert {:error, _} = Color.convert(rgb, Color.RGB, :Bogus)
    end
  end

  describe "convert and convert_many option checks" do
    @lab %Color.Lab{l: 50.0, a: 10.0, b: 10.0}
    @rgb %Color.RGB{r: 0.5, g: 0.5, b: 0.5, working_space: :SRGB}

    test "an invalid option is an error from every form, even for a same-space conversion" do
      for {arguments, argument} <- [
            {["red", Color.Lab, [intent: :bogus]], :intent},
            {["red", Color.RGB, :SRGB, [intent: :bogus]], :intent},
            {["red", Color.RGB, [working_space: :SRGB, intent: :bogus]], :intent},
            {[@lab, Color.Lab, [intent: :bogus]], :intent},
            {[@rgb, Color.RGB, :SRGB, [intent: :bogus]], :intent},
            {["red", Color.Lab, [adaptation: :bogus]], :adaptation},
            {["red", Color.SRGB, [adaptation: :bogus]], :adaptation},
            {[@lab, Color.Lab, [adaptation: :bogus]], :adaptation},
            {[@lab, Color.SRGB, [intent: :absolute_colorimetric, adaptation: :bogus]],
             :adaptation},
            {["red", Color.Lab, [bpc: :yes]], :bpc},
            {["red", Color.Lab, [adapation: :cat02]], :option},
            {["red", Color.Lab, [1, 2]], :options},
            {["red", Color.Lab, :SRGB], :options},
            {["red", Color.Lab, "x"], :options},
            {["red", Color.RGB, :SRGB, :x], :options},
            {["red", Color.Lab, [working_space: :SRGB]], :working_space},
            {["red", Color.Lab, :SRGB, []], :working_space}
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: ^argument} = error} =
                 apply(Color, :convert, arguments)

        assert is_binary(Exception.message(error))

        [color | rest] = arguments

        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 apply(Color, :convert_many, [[color] | rest])
      end
    end

    test "an improper list of options is an error" do
      xyz = %Color.XYZ{x: 0.4, y: 0.5, z: 0.6, illuminant: :D65, observer_angle: 2}

      for result <- [
            Color.sort(["red"], [{:by, :hue} | 1]),
            Color.convert("red", Color.Lab, [{:intent, :perceptual} | 1]),
            Color.convert_many(["red"], Color.Lab, [{:intent, :perceptual} | 1]),
            Color.Mix.mix("red", "blue", 0.5, [{:in, Color.Lab} | 1]),
            Color.Harmony.complementary("red", [{:in, Color.Oklch} | 1]),
            Color.Gamut.to_gamut("red", :SRGB, [{:method, :clip} | 1]),
            Color.to_css("red", [{:as, :hex} | 1]),
            Color.to_ansi("red", [{:mode, :truecolor} | 1]),
            Color.XYZ.adapt(xyz, :D50, [{:method, :bradford} | 1]),
            Color.ICtCp.from_xyz(xyz, [{:transfer, :pq} | 1])
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: :options}} = result
      end
    end

    test "options are checked even when convert_many has no colors" do
      assert {:error, %Color.InvalidArgumentError{argument: :intent}} =
               Color.convert_many([], Color.Lab, intent: :bogus)
    end

    test "a bad target, working space or color list is an error" do
      assert {:error, %Color.UnsupportedTargetError{}} = Color.convert("red", Color.Bogus)

      assert {:error, %Color.UnknownWorkingSpaceError{}} =
               Color.convert("red", Color.RGB, working_space: "SRGB")

      assert {:error, %Color.UnknownWorkingSpaceError{}} =
               Color.convert_many(["red"], Color.RGB, working_space: "SRGB")

      assert {:error, %Color.MissingWorkingSpaceError{}} = Color.convert("red", Color.RGB)

      assert {:error, %Color.InvalidArgumentError{argument: :colors}} =
               Color.convert_many(:x, Color.Lab)
    end

    test "every valid option is accepted" do
      for intent <- [:relative_colorimetric, :absolute_colorimetric, :perceptual, :saturation],
          adaptation <- Color.ChromaticAdaptation.adaptation_methods(),
          bpc <- [true, false] do
        options = [intent: intent, adaptation: adaptation, bpc: bpc]
        assert {:ok, %Color.Lab{}} = Color.convert("red", Color.Lab, options)
        assert {:ok, %Color.RGB{}} = Color.convert("red", Color.RGB, :P3_D65, options)
        assert {:ok, [%Color.SRGB{}]} = Color.convert_many(["red"], Color.SRGB, options)
      end
    end
  end

  describe "conversions between sRGB-based spaces" do
    defp gray_hex(level) do
      byte =
        level
        |> Integer.to_string(16)
        |> String.downcase()
        |> String.pad_leading(2, "0")

      "#" <> String.duplicate(byte, 3)
    end

    test "a CSS percentage gray rounds as a browser rounds it" do
      for percent <- 0..100 do
        expected = gray_hex(round(percent / 100 * 255))
        assert {:ok, ^expected} = Color.to_hex("hsl(0 0% #{percent}%)")
        assert {:ok, ^expected} = Color.to_hex("hwb(0 #{percent}% #{100 - percent}%)")
      end
    end

    test "every 8-bit gray round-trips through HSL, HSV and CMYK" do
      for level <- 0..255 do
        expected = gray_hex(level)
        fraction = level / 255
        assert {:ok, ^expected} = Color.to_hex(%Color.HSL{h: 0.0, s: 0.0, l: fraction})
        assert {:ok, ^expected} = Color.to_hex(%Color.HSV{h: 0.0, s: 0.0, v: fraction})

        assert {:ok, ^expected} =
                 Color.to_hex(%Color.CMYK{c: 0.0, m: 0.0, y: 0.0, k: 1 - fraction})
      end
    end

    test "a 50% gray is #808080 from HSL, HSV and CMYK" do
      for gray <- [
            %Color.HSL{h: 0.0, s: 0.0, l: 0.5},
            %Color.HSV{h: 0.0, s: 0.0, v: 0.5},
            %Color.CMYK{c: 0.0, m: 0.0, y: 0.0, k: 0.5}
          ] do
        assert {:ok, "#808080"} = Color.to_hex(gray)
      end
    end

    test "a gray stays exact between the sRGB-based spaces under every intent" do
      for options <- [
            [],
            [intent: :perceptual],
            [intent: :absolute_colorimetric],
            [bpc: true],
            [adaptation: :von_kries]
          ] do
        assert {:ok, %Color.SRGB{r: 0.5, g: 0.5, b: 0.5}} =
                 Color.convert(%Color.HSL{h: 0.0, s: 0.0, l: 0.5}, Color.SRGB, options)

        assert {:ok, %Color.HSL{h: +0.0, s: +0.0, l: 0.5}} =
                 Color.convert(%Color.SRGB{r: 0.5, g: 0.5, b: 0.5}, Color.HSL, options)

        assert {:ok, %Color.HSV{h: +0.0, s: +0.0, v: 0.5}} =
                 Color.convert(%Color.CMYK{c: 0.0, m: 0.0, y: 0.0, k: 0.5}, Color.HSV, options)
      end
    end

    test "HSL and HSV to sRGB are the same for a hue any number of turns away" do
      for step <- 0..24, turns <- [-1000, -3, -2, -1, 1, 2, 3, 1000], saturation <- [0.7, 1.3] do
        hue = step / 24

        for color <- [
              %Color.HSL{h: hue, s: saturation, l: 0.4},
              %Color.HSV{h: hue, s: saturation, v: 0.8}
            ] do
          %module{} = color
          {:ok, expected} = module.to_srgb(color)
          {:ok, srgb} = module.to_srgb(%{color | h: hue + turns})

          assert_in_delta srgb.r, expected.r, 1.0e-9
          assert_in_delta srgb.g, expected.g, 1.0e-9
          assert_in_delta srgb.b, expected.b, 1.0e-9
        end
      end
    end

    test "HSL to sRGB matches Color.HSL.to_srgb/1 across hue, saturation and lightness" do
      for h <- 0..360//15, s <- 0..100//10, l <- 0..100//10 do
        hsl = %Color.HSL{h: h / 360, s: s / 100, l: l / 100}
        {:ok, srgb} = Color.HSL.to_srgb(hsl)
        assert Color.convert(hsl, Color.SRGB) == {:ok, srgb}
      end
    end

    test "perceptual intent still maps an out-of-gamut HSL color into sRGB" do
      {:ok, srgb} =
        Color.convert(%Color.HSL{h: 0.0, s: 1.0, l: 1.2}, Color.SRGB, intent: :perceptual)

      assert Color.Gamut.in_gamut?(srgb, :SRGB)
    end
  end

  describe "struct input checks" do
    @struct_samples [
      %Color.XYZ{x: 0.4, y: 0.5, z: 0.6, illuminant: :D65, observer_angle: 2},
      %Color.XyY{x: 0.31, y: 0.33, yY: 0.5},
      %Color.Lab{l: 50.0, a: 10.0, b: 10.0},
      %Color.LCHab{l: 50.0, c: 10.0, h: 30.0},
      %Color.Luv{l: 50.0, u: 10.0, v: 10.0},
      %Color.LCHuv{l: 50.0, c: 10.0, h: 30.0},
      %Color.Oklab{l: 0.5, a: 0.1, b: 0.1},
      %Color.Oklch{l: 0.5, c: 0.1, h: 30.0},
      %Color.SRGB{r: 0.5, g: 0.4, b: 0.3},
      %Color.AdobeRGB{r: 0.5, g: 0.4, b: 0.3},
      %Color.AppleRGB{r: 0.5, g: 0.4, b: 0.3},
      %Color.Rec2020{r: 0.5, g: 0.4, b: 0.3},
      %Color.HSL{h: 0.1, s: 0.5, l: 0.5},
      %Color.HSV{h: 0.1, s: 0.5, v: 0.5},
      %Color.HSLuv{h: 30.0, s: 50.0, l: 50.0},
      %Color.HPLuv{h: 30.0, s: 50.0, l: 50.0},
      %Color.CMYK{c: 0.1, m: 0.2, y: 0.3, k: 0.1},
      %Color.YCbCr{y: 0.5, cb: 0.5, cr: 0.5},
      %Color.JzAzBz{jz: 0.01, az: 0.001, bz: 0.001},
      %Color.ICtCp{i: 0.3, ct: 0.01, cp: 0.01},
      %Color.IPT{i: 0.5, p: 0.01, t: 0.01},
      %Color.CAM16UCS{j: 50.0, a: 1.0, b: 1.0},
      %Color.RGB{r: 0.5, g: 0.4, b: 0.3, working_space: :SRGB}
    ]

    @parameter_fields [:alpha, :illuminant, :observer_angle, :working_space, :variant, :transfer]

    defp targets_for(%Color.RGB{}) do
      [{Color.RGB, :SRGB}, {Color.Lab, nil}]
    end

    defp targets_for(%Color.SRGB{}) do
      [{Color.SRGB, nil}, {Color.Lab, nil}]
    end

    defp targets_for(%module{}) do
      [{module, nil}, {Color.SRGB, nil}]
    end

    defp convert_to(color, {Color.RGB, working_space}) do
      Color.convert(color, Color.RGB, working_space)
    end

    defp convert_to(color, {target, nil}) do
      Color.convert(color, target)
    end

    test "a non-numeric channel is an error on the same-space and the XYZ path" do
      for color <- @struct_samples,
          {field, _value} <- Map.from_struct(color),
          field not in @parameter_fields,
          bad <- ["1", nil, :x],
          target <- targets_for(color) do
        bad_color = Map.put(color, field, bad)

        assert {:error, %Color.InvalidColorError{} = error} = convert_to(bad_color, target)
        assert Exception.message(error) =~ "not a number"
        assert {:error, _exception} = Color.new(bad_color)
      end
    end

    test "a bad alpha is an error and a good one is kept" do
      for color <- @struct_samples, target <- targets_for(color) do
        for alpha <- ["x", 2.0, -0.1] do
          assert {:error, %Color.InvalidComponentError{}} =
                   convert_to(%{color | alpha: alpha}, target)
        end

        assert {:ok, %{alpha: 0.5}} = convert_to(%{color | alpha: 0.5}, target)
      end
    end

    test "a bad parameter field is an error on the same-space path" do
      for color <- @struct_samples, target <- targets_for(color) do
        fields = Map.keys(Map.from_struct(color))

        for {field, bad} <- [
              illuminant: :D99,
              observer_angle: 7,
              variant: :bogus,
              transfer: :bogus,
              working_space: :Bogus
            ],
            field in fields do
          assert {:error, _exception} = convert_to(Map.put(color, field, bad), target)
        end
      end
    end

    test "a hue outside its range is wrapped and other values are unchanged" do
      assert {:ok, %Color.Oklch{l: 0.5, c: 0.1, h: 40.0}} =
               Color.convert(%Color.Oklch{l: 0.5, c: 0.1, h: 400.0}, Color.Oklch)

      assert {:ok, %Color.LCHab{h: 330.0}} =
               Color.convert(%Color.LCHab{l: 50.0, c: 10.0, h: -30.0}, Color.LCHab)

      assert {:ok, %Color.HSL{h: 0.25}} =
               Color.convert(%Color.HSL{h: 1.25, s: 0.5, l: 0.5}, Color.HSL)

      assert {:ok, %Color.Oklch{h: 30}} =
               Color.convert(%Color.Oklch{l: 0.5, c: 0.1, h: 30}, Color.Oklch)

      for color <- @struct_samples do
        target = hd(targets_for(color))
        assert {:ok, ^color} = convert_to(color, target)
      end
    end

    test "an XYZ value may leave its reference white unspecified" do
      assert {:ok, %Color.SRGB{}} = Color.convert(%Color.XYZ{x: 0.4, y: 0.5, z: 0.6}, Color.SRGB)
    end

    test "each space's own to_xyz returns an error for a bad struct" do
      for %module{} = color <- @struct_samples do
        assert {:ok, %Color.XYZ{}} = module.to_xyz(color)

        for {field, _value} <- Map.from_struct(color),
            field not in @parameter_fields,
            bad <- ["1", nil, :x] do
          assert {:error, %Color.InvalidColorError{}} = module.to_xyz(Map.put(color, field, bad)),
                 "#{inspect(module)} #{field}: #{inspect(bad)}"
        end

        for alpha <- [2.0, -0.1, :x] do
          assert {:error, %Color.InvalidComponentError{}} = module.to_xyz(%{color | alpha: alpha})
        end

        assert {:error, %Color.InvalidColorError{}} = module.to_xyz(nil)
      end

      for {color, field, bad} <- [
            {%Color.XYZ{x: 0.4, y: 0.5, z: 0.6}, :illuminant, :D99},
            {%Color.XyY{x: 0.31, y: 0.33, yY: 0.5}, :illuminant, :D99},
            {%Color.XyY{x: 0.31, y: 0.33, yY: 0.5}, :observer_angle, 7},
            {%Color.YCbCr{y: 0.5, cb: 0.5, cr: 0.5}, :variant, :bogus},
            {%Color.ICtCp{i: 0.3, ct: 0.01, cp: 0.01}, :transfer, :bogus},
            {%Color.RGB{r: 0.5, g: 0.4, b: 0.3, working_space: :SRGB}, :working_space, :Bogus}
          ] do
        %module{} = color
        assert {:error, _exception} = module.to_xyz(Map.put(color, field, bad))
      end
    end

    test "Color.to_xyz/1 checks the struct as convert does" do
      for color <- @struct_samples do
        assert {:ok, %Color.XYZ{}} = Color.to_xyz(color)

        for {field, _value} <- Map.from_struct(color),
            field not in @parameter_fields,
            bad <- ["1", nil, :x] do
          assert {:error, %Color.InvalidColorError{} = error} =
                   Color.to_xyz(Map.put(color, field, bad))

          assert Exception.message(error) =~ "not a number"
        end

        assert {:error, %Color.InvalidComponentError{}} = Color.to_xyz(%{color | alpha: 2.0})
      end

      assert {:error, %Color.InvalidColorError{}} = Color.to_xyz(%Color.XYZ{})
      assert {:error, _} = Color.to_xyz(%Color.YCbCr{y: 0.5, cb: 0.5, cr: 0.5, variant: :bogus})

      assert {:error, _} =
               Color.to_xyz(%Color.RGB{r: 0.5, g: 0.5, b: 0.5, working_space: :Bogus})
    end
  end

  describe "Color.new/1 and bare-list inputs" do
    test "new/1 from 3-element list creates sRGB with nil alpha" do
      assert {:ok, c} = Color.new([1.0, 0.5, 0.0])
      assert c.r == 1.0
      assert c.g == 0.5
      assert c.b == +0.0
      assert is_nil(c.alpha)
    end

    test "new/1 from 4-element list preserves alpha" do
      assert {:ok, c} = Color.new([1.0, 0.5, 0.0, 0.75])
      assert c.r == 1.0
      assert c.g == 0.5
      assert c.b == +0.0
      assert c.alpha == 0.75
    end

    test "new/1 integer list is assumed 0..255 and scaled" do
      assert {:ok, c} = Color.new([255, 128, 0])
      assert c.r == 1.0
      assert_in_delta c.g, 128 / 255, 1.0e-10
      assert c.b == +0.0
      assert is_nil(c.alpha)
    end

    test "new/1 integer list with alpha (0..255)" do
      assert {:ok, c} = Color.new([255, 0, 0, 128])
      assert c.r == 1.0
      assert c.g == +0.0
      assert c.b == +0.0
      assert_in_delta c.alpha, 128 / 255, 1.0e-10
    end

    test "new/1 rejects mixed integers and floats" do
      assert {:error, %Color.InvalidComponentError{reason: :mixed_types}} =
               Color.new([1.0, 0, 0])

      assert {:error, %Color.InvalidComponentError{reason: :mixed_types}} =
               Color.new([255, 0.5, 0])

      assert {:error, %Color.InvalidComponentError{reason: :mixed_types}} =
               Color.new([1, 2, 3, 0.5])
    end

    test "new/1 rejects out-of-range integers" do
      assert {:error, %Color.InvalidComponentError{reason: :out_of_range, range: {0, 255}}} =
               Color.new([300, 0, 0])

      assert {:error, %Color.InvalidComponentError{reason: :out_of_range}} =
               Color.new([-1, 0, 0])

      assert {:error, %Color.InvalidComponentError{reason: :out_of_range}} =
               Color.new([255, 255, 255, 256])
    end

    test "new/1 rejects out-of-range floats" do
      assert {:error, %Color.InvalidComponentError{reason: :out_of_range, range: {lo, hi}}} =
               Color.new([1.5, 0.0, 0.0])

      assert lo == +0.0
      assert hi == 1.0

      assert {:error, %Color.InvalidComponentError{reason: :out_of_range}} =
               Color.new([-0.1, 0.0, 0.0])

      assert {:error, %Color.InvalidComponentError{reason: :out_of_range}} =
               Color.new([0.0, 0.0, 0.0, 2.0])
    end

    test "new/1 rejects non-numeric list elements" do
      assert {:error, %Color.InvalidComponentError{reason: :not_numeric}} =
               Color.new([1.0, :red, 0.0])
    end

    test "new/1 integer list and equivalent float list produce the same color" do
      {:ok, from_ints} = Color.new([255, 128, 64])
      {:ok, from_floats} = Color.new([255 / 255, 128 / 255, 64 / 255])
      assert from_ints.r == from_floats.r
      assert from_ints.g == from_floats.g
      assert from_ints.b == from_floats.b
    end

    test "convert/2 accepts an integer list" do
      {:ok, lab_from_ints} = Color.convert([255, 0, 0], Color.Lab)
      {:ok, lab_from_floats} = Color.convert([1.0, 0.0, 0.0], Color.Lab)
      assert_in_delta lab_from_ints.l, lab_from_floats.l, 1.0e-10
      assert_in_delta lab_from_ints.a, lab_from_floats.a, 1.0e-10
      assert_in_delta lab_from_ints.b, lab_from_floats.b, 1.0e-10
    end

    test "new/1 from hex string" do
      assert {:ok, c} = Color.new("#ff0000")
      assert c.r == 1.0
      assert c.g == +0.0
      assert c.b == +0.0
    end

    test "new/1 from named color" do
      assert {:ok, %Color.SRGB{}} = Color.new("rebeccapurple")
    end

    test "new/1 passes structs through" do
      c = %Color.Lab{l: 50.0, a: 20.0, b: -10.0}
      assert {:ok, ^c} = Color.new(c)
    end

    test "convert/2 accepts a bare list and assumes sRGB" do
      {:ok, a} = Color.convert([1.0, 0.0, 0.0], Color.Lab)
      {:ok, b} = Color.convert(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0}, Color.Lab)
      assert a == b
    end

    test "convert/2 accepts a hex string" do
      {:ok, lab} = Color.convert("#ff0000", Color.Lab)
      assert_in_delta lab.l, 53.24, 1.0e-2
    end

    test "convert/3 accepts a list for Color.RGB target" do
      {:ok, rgb} = Color.convert([1.0, 1.0, 1.0], Color.RGB, :SRGB)
      assert_in_delta rgb.r, 1.0, 1.0e-10
      assert_in_delta rgb.g, 1.0, 1.0e-10
      assert_in_delta rgb.b, 1.0, 1.0e-10
    end

    test "convert/3 accepts working_space: in options keyword (API symmetry)" do
      {:ok, positional} = Color.convert([1.0, 0.5, 0.0], Color.RGB, :Rec2020)

      {:ok, keyword} =
        Color.convert([1.0, 0.5, 0.0], Color.RGB, working_space: :Rec2020)

      assert_in_delta positional.r, keyword.r, 1.0e-10
      assert_in_delta positional.g, keyword.g, 1.0e-10
      assert_in_delta positional.b, keyword.b, 1.0e-10
      assert positional.working_space == :Rec2020
      assert keyword.working_space == :Rec2020
    end

    test "convert_many/2 produces same result as map(convert/2)" do
      colors = ["red", "green", "blue", "white", "black", "#888"]

      {:ok, batch} = Color.convert_many(colors, Color.Lab)

      individually =
        Enum.map(colors, fn c ->
          {:ok, lab} = Color.convert(c, Color.Lab)
          lab
        end)

      assert batch == individually
    end

    test "convert_many/3 with positional working_space" do
      {:ok, list} = Color.convert_many([[1.0, 0.0, 0.0], [0.0, 1.0, 0.0]], Color.RGB, :Rec2020)
      assert length(list) == 2
      assert Enum.all?(list, &match?(%Color.RGB{working_space: :Rec2020}, &1))
    end

    test "convert_many/3 with working_space: in options" do
      {:ok, list} =
        Color.convert_many([[1.0, 0.0, 0.0], [0.0, 1.0, 0.0]], Color.RGB, working_space: :Rec2020)

      assert length(list) == 2
    end

    test "convert_many/4 supports rendering intents" do
      p3_red = %Color.RGB{r: 1.0, g: 0.0, b: 0.0, working_space: :P3_D65}

      {:ok, [%Color.RGB{working_space: :SRGB} = mapped]} =
        Color.convert_many([p3_red], Color.RGB, :SRGB, intent: :perceptual)

      assert mapped.r <= 1.0 + 1.0e-5
    end

    test "convert_many/2 halts on first error" do
      assert {:error, %Color.UnknownColorNameError{}} =
               Color.convert_many(["red", "notacolor", "blue"], Color.Lab)
    end

    test "convert_many/2 returns Color.MissingWorkingSpaceError for Color.RGB without working_space" do
      assert {:error, %Color.MissingWorkingSpaceError{}} =
               Color.convert_many(["red"], Color.RGB)
    end

    test "convert_many/2 accepts an empty list" do
      assert {:ok, []} = Color.convert_many([], Color.Lab)
    end

    test "convert/3 keyword form composes with rendering intent" do
      p3_red = %Color.RGB{r: 1.0, g: 0.0, b: 0.0, working_space: :P3_D65}

      {:ok, %Color.RGB{working_space: :SRGB} = mapped} =
        Color.convert(p3_red, Color.RGB,
          working_space: :SRGB,
          intent: :perceptual
        )

      assert mapped.r <= 1.0 + 1.0e-5
      assert mapped.r >= 0.0
    end
  end

  describe "Color.new/2 with space argument" do
    test "short atoms and module atoms both work" do
      assert {:ok, %Color.Lab{}} = Color.new([50.0, 20.0, -10.0], :lab)
      assert {:ok, %Color.Lab{}} = Color.new([50.0, 20.0, -10.0], Color.Lab)
      assert {:ok, %Color.Oklab{}} = Color.new([0.63, 0.22, 0.13], :oklab)
      assert {:ok, %Color.Oklab{}} = Color.new([0.63, 0.22, 0.13], Color.Oklab)
    end

    test "sRGB default matches explicit :srgb" do
      {:ok, default} = Color.new([1.0, 0.5, 0.0])
      {:ok, explicit} = Color.new([1.0, 0.5, 0.0], :srgb)
      assert default == explicit
    end

    test "integer form for sRGB, Adobe RGB, and CMYK" do
      assert {:ok, srgb} = Color.new([255, 128, 0], :srgb)
      assert srgb.__struct__ == Color.SRGB

      assert {:ok, adobe} = Color.new([255, 128, 0], :adobe_rgb)
      assert adobe.__struct__ == Color.AdobeRGB

      assert {:ok, cmyk} = Color.new([0, 128, 255, 0], :cmyk)
      assert cmyk.__struct__ == Color.CMYK
    end

    test "integer form rejected for non-RGB spaces" do
      for space <- [:lab, :oklab, :xyz, :hsl, :hsluv, :jzazbz, :oklch] do
        assert {:error, %Color.InvalidComponentError{reason: :integers_not_allowed}} =
                 Color.new([1, 2, 3], space),
               "space=#{inspect(space)}"
      end
    end

    test "permissive spaces accept out-of-nominal-range values" do
      # Wide-gamut Lab beyond ±128
      assert {:ok, %Color.Lab{}} = Color.new([50.0, 200.0, -200.0], :lab)
      # HDR Oklab beyond ±0.4
      assert {:ok, %Color.Oklab{}} = Color.new([1.5, 0.6, -0.6], :oklab)
      # HDR XYZ above Y=1
      assert {:ok, %Color.XYZ{}} = Color.new([5.0, 10.0, 5.0], :xyz)
    end

    test "cylindrical spaces wrap hue rather than erroring" do
      {:ok, a} = Color.new([0.7, 0.2, 30.0], :oklch)
      {:ok, b} = Color.new([0.7, 0.2, 390.0], :oklch)
      assert_in_delta a.h, b.h, 1.0e-10

      {:ok, c} = Color.new([0.7, 0.2, -45.0], :oklch)
      assert c.h == 315.0

      # HSL hue in [0, 1]
      {:ok, d} = Color.new([1.2, 0.5, 0.5], :hsl)
      assert_in_delta d.h, 0.2, 1.0e-10
    end

    test "HSLuv validates s/l in [0, 100]" do
      assert {:ok, %Color.HSLuv{h: +0.0, s: 50.0, l: 50.0}} =
               Color.new([0.0, 50.0, 50.0], :hsluv)

      # Hue wraps, s/l don't
      assert {:ok, _} = Color.new([360.0, 100.0, 100.0], :hsluv)
      assert {:error, _} = Color.new([0.0, 150.0, 50.0], :hsluv)
      assert {:error, _} = Color.new([0.0, 50.0, -10.0], :hsluv)
    end

    test "CMYK with 4 or 5 elements" do
      assert {:ok, %Color.CMYK{c: c_val, m: m_val, y: y_val, k: k_val, alpha: nil}} =
               Color.new([0.0, 0.5, 1.0, 0.0], :cmyk)

      assert c_val == +0.0
      assert m_val == 0.5
      assert y_val == 1.0
      assert k_val == +0.0

      assert {:ok, %Color.CMYK{alpha: 0.5}} = Color.new([0.0, 0.5, 1.0, 0.0, 0.5], :cmyk)
      assert {:error, _} = Color.new([0.0, 0.5, 1.0], :cmyk)
      assert {:error, _} = Color.new([0.0, 0.5, 1.0, 0.0, 0.5, 1.0], :cmyk)
    end

    test "CIE-space defaults to D65" do
      {:ok, lab} = Color.new([50.0, 20.0, -10.0], :lab)
      assert lab.illuminant == :D65
      assert lab.observer_angle == 2

      {:ok, xyz} = Color.new([0.5, 0.5, 0.5], :xyz)
      assert xyz.illuminant == :D65
    end

    test "unknown space returns error" do
      assert {:error, %Color.UnknownColorSpaceError{space: :notaspace}} =
               Color.new([0.0, 0.0, 0.0], :notaspace)
    end

    test "wrong element count returns error" do
      assert {:error, _} = Color.new([1.0, 2.0], :lab)
      assert {:error, _} = Color.new([1.0, 2.0, 3.0, 4.0, 5.0], :lab)
    end

    test "round-trip via convert/2 with explicit space" do
      # Build an Oklab directly from a list, convert through sRGB, and
      # back. The result should match the original modulo float noise.
      {:ok, original} = Color.new([0.6, 0.1, 0.1], :oklab)
      {:ok, srgb} = Color.convert(original, Color.SRGB)
      {:ok, back} = Color.convert(srgb, Color.Oklab)
      assert_in_delta back.l, original.l, 1.0e-6
      assert_in_delta back.a, original.a, 1.0e-6
      assert_in_delta back.b, original.b, 1.0e-6
    end

    test "alpha preserved in permissive space list" do
      assert {:ok, lab} = Color.new([50.0, 20.0, -10.0, 0.5], :lab)
      assert lab.alpha == 0.5
    end
  end

  describe "alpha preservation" do
    @srgb_with_alpha %Color.SRGB{r: 0.7, g: 0.5, b: 0.3, alpha: 0.42}

    @targets [
      Color.XYZ,
      Color.XyY,
      Color.Lab,
      Color.LCHab,
      Color.Luv,
      Color.LCHuv,
      Color.Oklab,
      Color.Oklch,
      Color.HSLuv,
      Color.HPLuv,
      Color.CMYK,
      Color.YCbCr,
      Color.JzAzBz,
      Color.ICtCp,
      Color.IPT,
      Color.CAM16UCS,
      Color.SRGB,
      Color.AdobeRGB,
      Color.AppleRGB,
      Color.Rec2020,
      Color.HSL,
      Color.HSV
    ]

    test "every target preserves alpha through convert/2" do
      for target <- @targets do
        {:ok, converted} = Color.convert(@srgb_with_alpha, target)

        assert converted.alpha == 0.42,
               "#{inspect(target)} dropped alpha: got #{inspect(converted.alpha)}"
      end
    end

    test "Color.RGB (linear) preserves alpha through convert/3" do
      {:ok, rgb} = Color.convert(@srgb_with_alpha, Color.RGB, :SRGB)
      assert rgb.alpha == 0.42
    end

    test "bare list with alpha preserves alpha into any target" do
      for target <- @targets do
        {:ok, converted} = Color.convert([0.7, 0.5, 0.3, 0.42], target)
        assert converted.alpha == 0.42, "#{inspect(target)} dropped list alpha"
      end
    end

    test "chromatic adaptation preserves alpha" do
      xyz = %Color.XYZ{
        x: 0.5,
        y: 0.5,
        z: 0.5,
        alpha: 0.33,
        illuminant: :D50,
        observer_angle: 2
      }

      {:ok, adapted} = Color.XYZ.adapt(xyz, :D65)
      assert adapted.alpha == 0.33
    end
  end

  describe "premultiplied alpha" do
    test "premultiply/1 scales sRGB channels by alpha" do
      c = %Color.SRGB{r: 1.0, g: 0.5, b: 0.25, alpha: 0.5}
      assert %Color.SRGB{r: 0.5, g: 0.25, b: 0.125, alpha: 0.5} = Color.premultiply(c)
    end

    test "premultiply/1 with nil alpha is identity" do
      c = %Color.SRGB{r: 1.0, g: 0.5, b: 0.25, alpha: nil}
      assert Color.premultiply(c) == c
    end

    test "premultiply then unpremultiply is identity (alpha > 0)" do
      c = %Color.SRGB{r: 0.7, g: 0.5, b: 0.3, alpha: 0.42}

      back =
        c
        |> Color.premultiply()
        |> Color.unpremultiply()

      assert_in_delta back.r, c.r, 1.0e-10
      assert_in_delta back.g, c.g, 1.0e-10
      assert_in_delta back.b, c.b, 1.0e-10
      assert back.alpha == c.alpha
    end

    test "unpremultiply/1 with zero alpha is identity" do
      c = %Color.SRGB{r: 0.0, g: 0.0, b: 0.0, alpha: 0.0}
      assert Color.unpremultiply(c) == c
    end

    test "premultiply/1 raises for non-RGB color spaces" do
      assert_raise ArgumentError, fn ->
        Color.premultiply(%Color.Lab{l: 50.0, a: 20.0, b: -10.0, alpha: 0.5})
      end
    end

    test "premultiply/1 works on linear Color.RGB" do
      c = %Color.RGB{r: 1.0, g: 0.5, b: 0.25, alpha: 0.5, working_space: :SRGB}

      assert %Color.RGB{r: 0.5, g: 0.25, b: 0.125, alpha: 0.5, working_space: :SRGB} =
               Color.premultiply(c)
    end
  end

  describe "chromatic adaptation" do
    test "Color.XYZ.adapt/3 rejects an unknown option" do
      xyz = %Color.XYZ{x: 0.2, y: 0.3, z: 0.4, illuminant: :D65, observer_angle: 2}

      assert {:error, %Color.InvalidArgumentError{argument: :option, value: :bogus}} =
               Color.XYZ.adapt(xyz, :D50, bogus: 1)

      assert {:error, %Color.InvalidArgumentError{argument: :options}} =
               Color.XYZ.adapt(xyz, :D50, :bradford)
    end

    test "adaptation matrices agree with the cone responses computed directly" do
      for method <- Color.ChromaticAdaptation.adaptation_methods(),
          {source, destination} <- [{:D50, :D65}, {:A, :D65}, {:D65, :F2}, {:P3_DCI, :D65}] do
        matrix =
          Color.ChromaticAdaptation.adaptation_matrix_list(source, 2, destination, 2, method)

        {rs, gs, bs} = Color.ChromaticAdaptation.ργβ(source, 2, method)
        {rd, gd, bd} = Color.ChromaticAdaptation.ργβ(destination, 2, method)
        adaptation = Map.fetch!(Color.ChromaticAdaptation.adaptations(), method)
        scale = [[rd / rs, 0.0, 0.0], [0.0, gd / gs, 0.0], [0.0, 0.0, bd / bs]]

        expected =
          adaptation.inverse_matrix
          |> Color.Conversion.Lindbloom.matmul3(scale)
          |> Color.Conversion.Lindbloom.matmul3(adaptation.matrix)

        for {row, expected_row} <- Enum.zip(matrix, expected),
            {value, expected_value} <- Enum.zip(row, expected_row) do
          assert_in_delta value, expected_value, 1.0e-12
        end
      end
    end

    test "conversions write nothing to :persistent_term" do
      count = :persistent_term.info().count
      xyz = %Color.XYZ{x: 0.4, y: 0.5, z: 0.6, illuminant: :A, observer_angle: 10}

      for working_space <- Map.keys(Color.RGB.WorkingSpace.rgb_working_spaces()) do
        {:ok, _} = Color.convert(xyz, Color.RGB, working_space)
      end

      for method <- Color.ChromaticAdaptation.adaptation_methods(),
          illuminant <- [:D50, :D65, :F11, :P3_DCI] do
        {:ok, _} = Color.XYZ.adapt(xyz, illuminant, method: method)
      end

      assert :persistent_term.info().count == count
    end

    test "an unknown illuminant, observer angle or method is an error, not a crash" do
      xyz = %Color.XYZ{x: 0.4, y: 0.5, z: 0.6, illuminant: :D65, observer_angle: 2}

      assert {:error, %Color.UnknownIlluminantError{illuminant: :D99}} =
               Color.XYZ.adapt(xyz, :D99)

      assert {:error, %Color.UnknownIlluminantError{}} =
               Color.XYZ.adapt(%{xyz | illuminant: :Bogus}, :D50)

      assert {:error, %Color.InvalidArgumentError{argument: :observer_angle, value: 5}} =
               Color.XYZ.adapt(xyz, :D50, observer_angle: 5)

      assert {:error, %Color.InvalidArgumentError{argument: :method, value: :bogus}} =
               Color.XYZ.adapt(xyz, :D50, method: :bogus)

      # An unknown destination is reported even though the source matches it
      # in name, rather than passed through unchanged.
      assert {:error, %Color.UnknownIlluminantError{}} =
               Color.XYZ.adapt(%{xyz | illuminant: :Bogus}, :Bogus)
    end

    test "an unknown observer angle is an error whose message can be read" do
      lab = %Color.Lab{l: 50.0, a: 0.0, b: 0.0, illuminant: :D65, observer_angle: 7}
      xyz = %Color.XYZ{x: 0.4, y: 0.5, z: 0.6, illuminant: :D65, observer_angle: 2}

      for result <- [
            Color.XYZ.adapt(xyz, :D50, observer_angle: 7),
            Color.convert(lab, Color.SRGB),
            Color.Tristimulus.tristimulus(:D50, nil),
            Color.Tristimulus.tristimulus(:D50, "x"),
            Color.Tristimulus.tristimulus(:D50, 7)
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: :observer_angle} = error} = result
        assert Exception.message(error) =~ "Valid values are [2, 10]"
        assert_raise Color.InvalidArgumentError, fn -> raise error end
      end
    end

    test "every InvalidComponentError has a readable message" do
      for error <- [
            %Color.InvalidComponentError{space: "Lab", value: 7, reason: :out_of_range},
            %Color.InvalidComponentError{space: "Lab", value: 7, reason: :something_else},
            %Color.InvalidComponentError{}
          ] do
        assert is_binary(Exception.message(error))
        refute Exception.message(error) =~ "FunctionClauseError"
      end
    end

    test "convert returns an error for a struct whose reference white is unknown" do
      bad_white = [illuminant: :Bogus]
      bad_angle = [observer_angle: 5]

      for fields <- [bad_white, bad_angle],
          color <- [
            struct(Color.Lab, [l: 50.0, a: 10.0, b: 10.0] ++ fields),
            struct(Color.LCHab, [l: 50.0, c: 10.0, h: 30.0] ++ fields),
            struct(Color.Luv, [l: 50.0, u: 10.0, v: 10.0] ++ fields),
            struct(Color.LCHuv, [l: 50.0, c: 10.0, h: 30.0] ++ fields),
            struct(
              Color.XYZ,
              [x: 0.4, y: 0.5, z: 0.6, illuminant: :D65, observer_angle: 2] ++ fields
            )
          ],
          target <- [Color.SRGB, Color.Lab, Color.Luv, Color.XyY, Color.Oklch],
          # A color already in the target space is returned unchanged.
          target != color.__struct__ do
        assert {:error, _exception} = Color.convert(color, target)
        assert {:error, _exception} = Color.convert_many([color], target)
      end

      xyz = %Color.XYZ{x: 0.4, y: 0.5, z: 0.6, illuminant: :D50, observer_angle: 2}

      assert {:error, %Color.InvalidArgumentError{argument: :adaptation}} =
               Color.convert(xyz, Color.SRGB, adaptation: :bogus)
    end

    test "illuminant aliases and string names still convert" do
      for illuminant <- [:P3_DCI, :Rec709, "d50", "D65"] do
        lab = %Color.Lab{l: 50.0, a: 10.0, b: 10.0, illuminant: illuminant}
        assert {:ok, %Color.SRGB{}} = Color.convert(lab, Color.SRGB)
      end
    end

    test "an unknown working space is an error, not a crash" do
      xyz = %Color.XYZ{x: 0.4, y: 0.5, z: 0.6, illuminant: :D65, observer_angle: 2}
      rgb = %Color.RGB{r: 0.5, g: 0.5, b: 0.5, working_space: :Bogus}

      assert {:error, %Color.UnknownWorkingSpaceError{working_space: :Bogus}} =
               Color.RGB.from_xyz(xyz, :Bogus)

      assert {:error, %Color.UnknownWorkingSpaceError{working_space: :Bogus}} =
               Color.RGB.to_xyz(rgb)

      assert {:error, %Color.UnknownWorkingSpaceError{}} = Color.convert(rgb, Color.Lab)
    end

    # Lindbloom's published Bradford D50 -> D65 of his D50 reference
    # white should equal his D65 reference white:
    #   D50 (0.96422, 1.0, 0.82521) -> D65 (0.95047, 1.0, 1.08883).
    test "Bradford adapts D50 white to D65 white" do
      d50 = %Color.XYZ{x: 0.96422, y: 1.0, z: 0.82521, illuminant: :D50, observer_angle: 2}
      {:ok, d65} = Color.XYZ.adapt(d50, :D65)
      assert_in_delta d65.x, 0.95047, 1.0e-5
      assert_in_delta d65.y, 1.0, 1.0e-5
      assert_in_delta d65.z, 1.08883, 1.0e-5
      assert d65.illuminant == :D65
    end

    test "Bradford round-trips D50 -> D65 -> D50 within 1e-6" do
      d50_in = %Color.XYZ{x: 0.5, y: 0.4, z: 0.3, illuminant: :D50, observer_angle: 2}
      {:ok, d65} = Color.XYZ.adapt(d50_in, :D65)
      {:ok, d50_out} = Color.XYZ.adapt(d65, :D50)
      assert_in_delta d50_out.x, d50_in.x, 1.0e-6
      assert_in_delta d50_out.y, d50_in.y, 1.0e-6
      assert_in_delta d50_out.z, d50_in.z, 1.0e-6
    end

    # Worked out in exact arithmetic from the published matrices, not from
    # the ones in `Color.ChromaticAdaptation`. White and a round trip come out
    # right with a wrong matrix too, as long as its inverse goes with it.
    test "every supported adaptation method adapts saturated colors from D65 to D50" do
      expected = [
        {:xyz_scaling, {0.40578661, 0.2, 0.01515774}, {0.20289331, 0.1, 0.68209822}},
        {:bradford, {0.42269928, 0.20957286, 0.01435756}, {0.16673663, 0.08961273, 0.67657594}},
        {:von_kries, {0.41643541, 0.20151539, 0.01515774}, {0.1618197, 0.09966874, 0.68209822}},
        {:sharp, {0.42588552, 0.21186273, 0.01340574}, {0.17486345, 0.0921545, 0.68160403}},
        {:cmccat2000, {0.41993913, 0.20689406, 0.01384528}, {0.17049016, 0.09346467, 0.68661835}},
        {:cat02, {0.42209843, 0.20880735, 0.0140922}, {0.16410668, 0.08567258, 0.68526208}}
      ]

      methods = Enum.map(expected, &elem(&1, 0))
      assert Enum.sort(methods) == Enum.sort(Color.ChromaticAdaptation.adaptation_methods())

      red = %Color.XYZ{x: 0.4, y: 0.2, z: 0.02, illuminant: :D65, observer_angle: 2}
      blue = %Color.XYZ{x: 0.2, y: 0.1, z: 0.9, illuminant: :D65, observer_angle: 2}

      for {method, red_d50, blue_d50} <- expected,
          {color, {x, y, z}} <- [{red, red_d50}, {blue, blue_d50}] do
        {:ok, adapted} = Color.XYZ.adapt(color, :D50, method: method)
        assert_in_delta adapted.x, x, 1.0e-6, "#{method} x"
        assert_in_delta adapted.y, y, 1.0e-6, "#{method} y"
        assert_in_delta adapted.z, z, 1.0e-6, "#{method} z"
      end
    end

    test "every supported adaptation method round-trips D50 <-> D65" do
      for method <- [:xyz_scaling, :bradford, :von_kries, :sharp, :cmccat2000, :cat02] do
        d50_in = %Color.XYZ{x: 0.5, y: 0.4, z: 0.3, illuminant: :D50, observer_angle: 2}
        {:ok, d65} = Color.XYZ.adapt(d50_in, :D65, method: method)
        {:ok, d50_out} = Color.XYZ.adapt(d65, :D50, method: method)
        assert_in_delta d50_out.x, d50_in.x, 1.0e-4, "#{method} x"
        assert_in_delta d50_out.y, d50_in.y, 1.0e-4, "#{method} y"
        assert_in_delta d50_out.z, d50_in.z, 1.0e-4, "#{method} z"
      end
    end

    test "Color.convert auto-adapts for D65-locked targets" do
      # The same Lab triple under D50 vs D65 should produce DIFFERENT
      # sRGB values (because the source XYZ differs). If auto-adapt
      # wasn't happening, the call would either error out or produce
      # identical wrong results.
      lab_d50 = %Color.Lab{l: 50.0, a: 20.0, b: -10.0, illuminant: :D50}
      lab_d65 = %Color.Lab{l: 50.0, a: 20.0, b: -10.0, illuminant: :D65}

      {:ok, srgb_from_d50} = Color.convert(lab_d50, Color.SRGB)
      {:ok, srgb_from_d65} = Color.convert(lab_d65, Color.SRGB)

      refute_in_delta srgb_from_d50.r, srgb_from_d65.r, 1.0e-4
    end

    test "adapting an XYZ to its own illuminant is an identity" do
      xyz = %Color.XYZ{x: 0.5, y: 0.4, z: 0.3, illuminant: :D65, observer_angle: 2}
      {:ok, out} = Color.XYZ.adapt(xyz, :D65)
      assert out == xyz
    end
  end

  describe "Color.ANSI" do
    test "parse/1 with a value that is not a binary is an error" do
      for value <- [nil, :x, 1] do
        assert {:error, %Color.InvalidArgumentError{argument: :sequence}} =
                 Color.ANSI.parse(value)
      end
    end

    test "to_ansi/2 returns an error for a bad option" do
      for {options, argument} <- [
            {[mode: :bogus], :mode},
            {[mode: nil], :mode},
            {[layer: :bogus], :layer},
            {[layer: "background"], :layer},
            {[bogus: 1], :option},
            {:not_a_list, :options}
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 Color.to_ansi("red", options)
      end
    end

    test "to_ansi/2 returns an error for a bad color" do
      assert {:error, %Color.UnknownColorNameError{}} = Color.to_ansi("not-a-color")
    end

    test "to_string/2 and wrap/3 raise a typed error for a bad option" do
      assert_raise Color.InvalidArgumentError, fn -> Color.ANSI.to_string("red", mode: :x) end
      assert_raise Color.InvalidArgumentError, fn -> Color.ANSI.to_string("red", layer: :x) end
      assert_raise Color.InvalidArgumentError, fn -> Color.ANSI.wrap("hi", "red", mode: :x) end
    end

    test "every mode and layer combination encodes" do
      for mode <- [:truecolor, :ansi256, :ansi16], layer <- [:foreground, :background] do
        assert {:ok, "\e[" <> _rest} = Color.to_ansi("red", mode: mode, layer: layer)
      end
    end

    test "to_string/2 truecolor foreground" do
      assert Color.ANSI.to_string("red") == "\e[38;2;255;0;0m"
      assert Color.ANSI.to_string("#00ff00") == "\e[38;2;0;255;0m"
      assert Color.ANSI.to_string([0, 0, 255]) == "\e[38;2;0;0;255m"
    end

    test "to_string/2 truecolor background" do
      assert Color.ANSI.to_string("red", layer: :background) == "\e[48;2;255;0;0m"
    end

    test "to_string/2 ansi256" do
      assert Color.ANSI.to_string("red", mode: :ansi256) == "\e[38;5;196m"
      assert Color.ANSI.to_string("black", mode: :ansi256) == "\e[38;5;0m"
      # Pure white is an exact match for both palette index 15 (bright
      # white) and 231 (cube corner). Either is acceptable — the
      # encoder picks whichever comes first.
      assert Color.ANSI.to_string("white", mode: :ansi256) in [
               "\e[38;5;15m",
               "\e[38;5;231m"
             ]

      # Background form
      assert Color.ANSI.to_string("red", mode: :ansi256, layer: :background) ==
               "\e[48;5;196m"
    end

    test "to_string/2 ansi16" do
      # Pure red maps to bright red (index 9) rather than dim red (1)
      # because (255, 0, 0) is perceptually closer to (255, 85, 85)
      # than to (170, 0, 0).
      assert Color.ANSI.to_string("red", mode: :ansi16) == "\e[91m"

      # Background form uses 101 rather than 91
      assert Color.ANSI.to_string("red", mode: :ansi16, layer: :background) ==
               "\e[101m"

      # Dim red matches the standard palette
      dim = %Color.SRGB{r: 170 / 255, g: 0.0, b: 0.0}
      assert Color.ANSI.to_string(dim, mode: :ansi16) == "\e[31m"
    end

    test "to_string/2 converts non-sRGB inputs" do
      lab_red = %Color.Lab{l: 53.2408, a: 80.0925, b: 67.2032}
      assert Color.ANSI.to_string(lab_red) == "\e[38;2;255;0;0m"
    end

    test "to_string/2 raises on unknown mode" do
      assert_raise Color.InvalidArgumentError, ~r/Invalid mode :nonsense/, fn ->
        Color.ANSI.to_string("red", mode: :nonsense)
      end
    end

    test "parse/1 16-colour foreground" do
      assert {:ok, %Color.SRGB{} = c, :foreground} = Color.ANSI.parse("\e[31m")
      assert Color.to_hex!(c) == "#aa0000"
    end

    test "parse/1 16-colour background" do
      assert {:ok, _c, :background} = Color.ANSI.parse("\e[41m")
    end

    test "parse/1 bright 16-colour" do
      assert {:ok, c, :foreground} = Color.ANSI.parse("\e[91m")
      assert Color.to_hex!(c) == "#ff5555"

      assert {:ok, _, :background} = Color.ANSI.parse("\e[101m")
    end

    test "parse/1 256-colour" do
      assert {:ok, c, :foreground} = Color.ANSI.parse("\e[38;5;196m")
      assert Color.to_hex!(c) == "#ff0000"

      assert {:ok, c, :background} = Color.ANSI.parse("\e[48;5;21m")
      # Cube index 21 = (0, 0, 255)
      assert Color.to_hex!(c) == "#0000ff"
    end

    test "parse/1 truecolor" do
      assert {:ok, c, :foreground} = Color.ANSI.parse("\e[38;2;123;45;67m")
      assert Color.to_hex!(c) == "#7b2d43"
    end

    test "parse/1 ignores style parameters before the colour" do
      assert {:ok, c, :foreground} = Color.ANSI.parse("\e[1;31m")
      assert Color.to_hex!(c) == "#aa0000"
    end

    test "parse/1 ignores style parameters after the colour" do
      assert {:ok, c, :foreground} = Color.ANSI.parse("\e[31;1m")
      assert Color.to_hex!(c) == "#aa0000"
    end

    test "parse/1 returns an error on the reset sequence" do
      assert {:error, %Color.ANSI.ParseError{reason: :no_colour_param}} =
               Color.ANSI.parse("\e[0m")
    end

    test "parse/1 returns an error for a truecolor channel that is out of range or not a number" do
      for sequence <- [
            "\e[38;2;300;0;0m",
            "\e[38;2;10;x;0m",
            "\e[48;2;10;20;-1m",
            "\e[38;2;1.5;0;0m"
          ] do
        assert {:error, %Color.ANSI.ParseError{reason: :bad_rgb}} = Color.ANSI.parse(sequence)
      end
    end

    test "parse/1 returns an error on a bold-only sequence" do
      assert {:error, %Color.ANSI.ParseError{reason: :no_colour_param}} =
               Color.ANSI.parse("\e[1m")
    end

    test "parse/1 returns an error when the sequence is missing the CSI" do
      assert {:error, %Color.ANSI.ParseError{reason: :no_csi}} =
               Color.ANSI.parse("31m")
    end

    test "parse/1 returns an error when the sequence is missing the terminator" do
      assert {:error, %Color.ANSI.ParseError{reason: :no_terminator}} =
               Color.ANSI.parse("\e[31")
    end

    test "parse/1 returns an error on an out-of-range 256-colour index" do
      assert {:error, %Color.ANSI.ParseError{reason: :bad_index}} =
               Color.ANSI.parse("\e[38;5;999m")
    end

    test "parse/1 returns an error on out-of-range truecolor bytes" do
      assert {:error, %Color.ANSI.ParseError{reason: :bad_rgb}} =
               Color.ANSI.parse("\e[38;2;300;0;0m")
    end

    test "a parameter with more digits than any color takes is an error" do
      digits = String.duplicate("9", 1_400_000)

      for {parameters, reason} <- [
            {"38;5;#{digits}", :bad_index},
            {"38;5;-#{digits}", :bad_index},
            {"48;2;#{digits};0;0", :bad_rgb},
            {"38;2;0;0;#{digits}", :bad_rgb},
            {digits, :no_colour_param}
          ] do
        assert {:error, %Color.ANSI.ParseError{reason: ^reason}} =
                 Color.ANSI.parse("\e[#{parameters}m")
      end
    end

    test "leading zeros in a parameter are ignored" do
      zeros = String.duplicate("0", 1_400_000)

      for parameter <- ["005", zeros <> "5"] do
        assert Color.ANSI.parse("\e[38;5;#{parameter}m") == Color.ANSI.parse("\e[38;5;5m")
      end

      assert {:ok, _color, :foreground} = Color.ANSI.parse("\e[38;5;000m")
    end

    test "to_string/2 |> parse/1 round-trip (truecolor)" do
      for hex <- ["#ff0000", "#00ff00", "#0000ff", "#abcdef", "#123456"] do
        encoded = Color.ANSI.to_string(hex)
        assert {:ok, srgb, :foreground} = Color.ANSI.parse(encoded)
        assert Color.to_hex!(srgb) == hex
      end
    end

    test "wrap/3 wraps text in colour + reset" do
      assert Color.ANSI.wrap("hello", "red") ==
               "\e[38;2;255;0;0mhello\e[0m"

      assert Color.ANSI.wrap("hi", "red", mode: :ansi16) ==
               "\e[91mhi\e[0m"
    end

    test "nearest_256 and nearest_16 return sane values" do
      assert Color.ANSI.nearest_256("#ff0000") == 196
      assert Color.ANSI.nearest_256("#000000") == 0
      # Pure white is an exact match for both 15 (bright white) and
      # 231 (cube corner).
      assert Color.ANSI.nearest_256("#ffffff") in [15, 231]
      assert Color.ANSI.nearest_256([128, 128, 128]) in 240..248

      assert Color.ANSI.nearest_16("#000000") == 0
      assert Color.ANSI.nearest_16("#ffffff") == 15
    end

    test "palette_256/0 and palette_16/0 return the expected data" do
      assert length(Color.ANSI.palette_256()) == 256
      assert length(Color.ANSI.palette_16()) == 16

      # Cube index 21 = (0, 0, 255)
      assert Enum.find(Color.ANSI.palette_256(), &match?({21, _}, &1)) ==
               {21, {0, 0, 255}}

      # Last grayscale entry is index 255 = (238, 238, 238)
      assert Enum.find(Color.ANSI.palette_256(), &match?({255, _}, &1)) ==
               {255, {238, 238, 238}}
    end
  end

  describe "a hex string with a character that is not a hex digit" do
    @bad_digits ["é", "ｆ", "e\u0301", "\r\n", "\xFF", "+", "-", "_", "g", " "]

    test "is an error at every position of every length" do
      for length <- [3, 4, 6, 8], position <- 0..(length - 1), digit <- @bad_digits do
        hex =
          "a"
          |> List.duplicate(length)
          |> List.replace_at(position, digit)
          |> Enum.join()

        assert {:error, %Color.InvalidHexError{reason: :bad_byte, hex: ^hex}} =
                 Color.SRGB.parse("#" <> hex)
      end
    end

    test "is an error from every function that reads a color" do
      for hex <- ["#ff00é0", "#12345é", "#ｆｆ0000", "#+1+2+3"] do
        for result <- [
              Color.new(hex),
              Color.convert(hex, Color.Lab),
              Color.to_hex(hex),
              Color.sort([hex]),
              Color.CSS.parse(hex),
              Color.CSS.parse("color-mix(in srgb, #{hex}, red)"),
              Color.CSS.parse("rgb(from #{hex} r g b)")
            ] do
          assert {:error, %Color.InvalidHexError{reason: :bad_byte}} = result, hex
        end

        refute Color.color?(hex)
      end
    end

    test "the digits of a valid hex string are read in either letter case" do
      assert Color.SRGB.parse("#FF8000CC") == Color.SRGB.parse("#ff8000cc")
      assert Color.SRGB.parse("#F80C") == Color.SRGB.parse("#ff8800cc")
      assert Color.SRGB.parse("F80") == Color.SRGB.parse("#ff8800")
      assert {:ok, %Color.SRGB{r: 1.0, g: +0.0, b: 0.2, alpha: 0.8}} = Color.new("#FF0033CC")
    end
  end

  describe "Color.to_hex!/1 and Color.to_css!/1,2" do
    test "to_css/2 returns an error for a bad option" do
      for {options, argument} <- [
            {[as: :bogus], :as},
            {[as: "hex"], :as},
            {[bogus: 1], :option},
            {:not_a_list, :options}
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 Color.to_css("red", options)
      end
    end

    test "Color.CSS.to_css/2 raises a typed error for a bad :as" do
      assert_raise Color.InvalidArgumentError, fn ->
        Color.CSS.to_css(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0}, as: :bogus)
      end
    end

    test "to_css/2 honours every :as form for any color" do
      oklch = %Color.Oklch{l: 0.6279553658442184, c: 0.2576833013078247, h: 29.23388010264005}

      assert Color.to_css(oklch, as: :rgb) == {:ok, "rgb(255 0 0)"}
      assert Color.to_css(oklch, as: :hex) == {:ok, "#ff0000"}
      assert Color.to_css(oklch, as: :color) == {:ok, "color(srgb 1 0 0)"}
      assert Color.to_css(oklch, as: :hsl) == {:ok, "hsl(0 100% 50%)"}
      assert {:ok, "lab(" <> _} = Color.to_css(oklch, as: :lab)
      assert {:ok, "lch(" <> _} = Color.to_css(oklch, as: :lch)
      assert {:ok, "oklab(" <> _} = Color.to_css("red", as: :oklab)
      assert Color.to_css("red", as: :oklch) == {:ok, "oklch(62.7955% 0.2577 29.2339)"}
    end

    test "to_css/2 as: :color keeps a color() color in its own space" do
      {:ok, p3} = Color.CSS.parse("color(display-p3 1 0 0)")
      assert Color.to_css(p3, as: :color) == {:ok, "color(display-p3 1 0 0)"}
    end

    test "to_hex accepts any input form" do
      assert Color.to_hex!("#ff0000") == "#ff0000"
      assert Color.to_hex!("red") == "#ff0000"
      assert Color.to_hex!(:rebecca_purple) == "#663399"
      assert Color.to_hex!([1.0, 0.0, 0.0]) == "#ff0000"
      assert Color.to_hex!([255, 128, 0]) == "#ff8000"
      assert Color.to_hex!(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0}) == "#ff0000"
    end

    test "to_hex converts non-sRGB colours through sRGB first" do
      # Lab red ≈ sRGB red
      lab = %Color.Lab{l: 53.2408, a: 80.0925, b: 67.2032}
      assert Color.to_hex!(lab) == "#ff0000"
    end

    test "to_hex emits #rrggbbaa for translucent alpha" do
      assert Color.to_hex!(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.5}) ==
               "#ff000080"
    end

    test "to_hex raises a typed exception on invalid input" do
      assert_raise Color.InvalidComponentError, fn ->
        Color.to_hex!([1.5, 0.0, 0.0])
      end

      assert_raise Color.UnknownColorNameError, fn ->
        Color.to_hex!("notacolor")
      end
    end

    test "to_css returns the canonical per-struct form" do
      assert Color.to_css!(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0}) == "rgb(255 0 0)"

      assert Color.to_css!(%Color.Lab{l: 50.0, a: 40.0, b: 30.0, illuminant: :D50}) ==
               "lab(50% 40 30)"

      assert Color.to_css!(%Color.Oklch{l: 0.7, c: 0.15, h: 180.0}) == "oklch(70% 0.15 180)"
    end

    test "to_css accepts string + atom + list inputs via new/1" do
      assert Color.to_css!("#ff0000") == "rgb(255 0 0)"
      assert Color.to_css!("rebeccapurple") == "rgb(102 51 153)"
      assert Color.to_css!(:red) == "rgb(255 0 0)"
      assert Color.to_css!([1.0, 0.5, 0.0]) == "rgb(255 128 0)"
      assert Color.to_css!([255, 0, 0]) == "rgb(255 0 0)"
    end

    test "to_css preserves alpha" do
      assert Color.to_css!(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.5}) ==
               "rgb(255 0 0 / 0.5)"
    end

    test "to_css honours the :as option for sRGB" do
      red = %Color.SRGB{r: 1.0, g: 0.0, b: 0.0}
      assert Color.to_css!(red, as: :hex) == "#ff0000"
      assert Color.to_css!(red, as: :rgb) == "rgb(255 0 0)"
      assert Color.to_css!(red, as: :color) == "color(srgb 1 0 0)"
    end

    test "to_css raises a typed exception on invalid input" do
      assert_raise Color.InvalidComponentError, fn ->
        Color.to_css!([300, 0, 0])
      end
    end

    test "to_ansi delegates to Color.ANSI.to_string" do
      assert Color.to_ansi!("red") == Color.ANSI.to_string("red")
      assert Color.to_ansi!("red", mode: :ansi256) == "\e[38;5;196m"
      assert Color.to_ansi!("red", mode: :ansi16) == "\e[91m"
      assert Color.to_ansi!("red", layer: :background) == "\e[48;2;255;0;0m"

      # Accepts non-sRGB input via new/1
      lab_red = %Color.Lab{l: 53.2408, a: 80.0925, b: 67.2032}
      assert Color.to_ansi!(lab_red) == "\e[38;2;255;0;0m"
    end

    test "to_ansi raises a typed exception on invalid input" do
      assert_raise Color.InvalidComponentError, fn ->
        Color.to_ansi!([1.5, 0.0, 0.0])
      end
    end
  end

  describe "Tier 1 features" do
    test "Color.Contrast.wcag_ratio is symmetric and clamped to [1, 21]" do
      assert_in_delta Color.Contrast.wcag_ratio("white", "black"), 21.0, 0.01
      assert_in_delta Color.Contrast.wcag_ratio("black", "white"), 21.0, 0.01
      assert_in_delta Color.Contrast.wcag_ratio("red", "red"), 1.0, 0.01
    end

    test "Color.Contrast.apca has opposite sign for reversed polarity" do
      a = Color.Contrast.apca("black", "white")
      b = Color.Contrast.apca("white", "black")
      assert a > 0
      assert b < 0
    end

    test "Color.Mix.gradient(_, _, n) returns exactly n colors including endpoints" do
      {:ok, colors} = Color.Mix.gradient("red", "blue", 7)
      assert length(colors) == 7
      [first | _] = colors
      last = List.last(colors)
      assert_in_delta first.r, 1.0, 1.0e-6
      assert_in_delta first.b, 0.0, 1.0e-6
      assert_in_delta last.r, 0.0, 1.0e-6
      assert_in_delta last.b, 1.0, 1.0e-6
    end

    test "Color.Mix.mix respects :hue :shorter vs :longer" do
      {:ok, shorter} = Color.Mix.mix("red", "lime", 0.5, in: Color.Oklch, hue: :shorter)
      {:ok, longer} = Color.Mix.mix("red", "lime", 0.5, in: Color.Oklch, hue: :longer)
      # The two paths should produce visibly different colors.
      diff = abs(shorter.r - longer.r) + abs(shorter.g - longer.g) + abs(shorter.b - longer.b)
      assert diff > 0.1
    end

    test "Color.Gamut.in_gamut? rejects out-of-sRGB Display P3 colors" do
      # Display P3 "red" = (1, 0, 0) in P3 primaries is outside sRGB.
      p3_red = %Color.RGB{r: 1.0, g: 0.0, b: 0.0, working_space: :P3_D65}
      refute Color.Gamut.in_gamut?(p3_red, :SRGB)
      assert Color.Gamut.in_gamut?(p3_red, :P3_D65)
    end

    test "Color.Gamut.to_gamut :oklch produces an sRGB-valid color" do
      # A highly saturated oklch color that's outside sRGB.
      out = %Color.Oklch{l: 0.7, c: 0.4, h: 30.0}
      {:ok, mapped} = Color.Gamut.to_gamut(out, :SRGB)
      assert Color.Gamut.in_gamut?(mapped, :SRGB)
    end

    test "Color.Gamut.to_gamut/3 leaves an in-gamut color in its own space unchanged" do
      colors = [
        {%Color.SRGB{r: 0.3, g: 0.5, b: 0.7, alpha: 0.5}, :SRGB},
        {%Color.SRGB{r: 1.0, g: 1.0, b: 1.0}, :SRGB},
        {%Color.SRGB{r: 0.0, g: 0.0, b: 0.0}, :SRGB},
        {%Color.AdobeRGB{r: 0.3, g: 0.5, b: 0.7}, :Adobe},
        {%Color.AppleRGB{r: 0.3, g: 0.5, b: 0.7}, :Apple},
        {%Color.Rec2020{r: 0.3, g: 0.5, b: 0.7}, :Rec2020},
        {%Color.RGB{r: 0.3, g: 0.5, b: 0.7, working_space: :P3_D65}, :P3_D65}
      ]

      for {color, working_space} <- colors, method <- [:oklch, :clip] do
        assert Color.Gamut.to_gamut(color, working_space, method: method) == {:ok, color}
      end
    end

    test "Color.Gamut.to_gamut/3 converts an in-gamut color without mapping it" do
      lab = %Color.Lab{l: 50.0, a: 20.0, b: -30.0}
      assert Color.Gamut.to_gamut(lab, :SRGB) == Color.convert(lab, Color.SRGB)
    end

    test "Color.Gamut.to_gamut/3 clamps a color just outside the gamut" do
      {:ok, mapped} = Color.Gamut.to_gamut(%Color.SRGB{r: 1.0000001, g: 0.5, b: -1.0e-7}, :SRGB)

      assert mapped.r <= 1.0
      assert mapped.b >= 0.0
    end

    test "Color.Gamut.to_gamut/3 still rejects an unknown method and an invalid color" do
      assert {:error, %Color.UnknownGamutMethodError{method: :bogus}} =
               Color.Gamut.to_gamut("red", :SRGB, method: :bogus)

      assert {:error, _} = Color.Gamut.to_gamut("notacolor", :SRGB)
      assert {:error, _} = Color.Gamut.to_gamut("red", :Bogus)
    end

    test "Color.Harmony.complementary returns two colors 180° apart" do
      {:ok, [_a, _b] = pair} = Color.Harmony.complementary("red")
      assert length(pair) == 2
    end

    test "Color.Harmony.triadic returns three distinct colors" do
      {:ok, [a, b, c] = triple} = Color.Harmony.triadic("red")
      assert length(triple) == 3
      assert a != b
      assert a != c
      assert b != c
    end

    test "Color.Temperature.cct |> xy round-trip (McCamy approximation range)" do
      # McCamy's approximation has O(±2 K) error near D65 but degrades
      # at the extremes. Tighten for the core [4000, 7000] range and
      # loosen for the rest.
      for {t, tol} <- [{2856, 20}, {5000, 10}, {5500, 10}, {6504, 5}, {9300, 300}] do
        {x, y} = Color.Temperature.xy(t)
        back = Color.Temperature.cct({x, y})
        assert_in_delta back, t, tol, "T=#{t}"
      end
    end

    test "Color.CSS.parse + to_css round-trip for rgb()" do
      {:ok, c} = Color.CSS.parse("rgb(255 128 0 / 50%)")
      css = Color.CSS.to_css(c)
      assert css == "rgb(255 128 0 / 0.5)"
    end

    test "Color.CSS.parse recognises all CSS Color 4 functions" do
      inputs = [
        "#ff0000",
        "rgb(255 0 0)",
        "rgba(255, 0, 0, 0.5)",
        "hsl(0 100% 50%)",
        "hwb(0 0% 0%)",
        "lab(50% 40 30)",
        "lch(50% 50 30)",
        "oklab(63% 0.2 0.1)",
        "oklch(63% 0.2 30)",
        "color(srgb 1 0 0)",
        "color(display-p3 1 0 0)",
        "color(rec2020 1 0 0)",
        "color(xyz-d65 0.95 1 1.08)",
        "rebeccapurple"
      ]

      for input <- inputs do
        assert {:ok, _} = Color.CSS.parse(input), "failed: #{inspect(input)}"
      end
    end

    test "Color.Blend.blend multiply against white is identity" do
      for source <- ["#ff0000", "#00ff00", "#555555", "#c6a88c"] do
        {:ok, original} = Color.convert(source, Color.SRGB)
        {:ok, blended} = Color.Blend.blend("white", source, :multiply)
        assert_in_delta blended.r, original.r, 1.0e-10
        assert_in_delta blended.g, original.g, 1.0e-10
        assert_in_delta blended.b, original.b, 1.0e-10
      end
    end

    test "Color.Blend.blend screen against black is identity" do
      for source <- ["#ff0000", "#00ff00", "#c6a88c"] do
        {:ok, original} = Color.convert(source, Color.SRGB)
        {:ok, blended} = Color.Blend.blend("black", source, :screen)
        assert_in_delta blended.r, original.r, 1.0e-10
        assert_in_delta blended.g, original.g, 1.0e-10
        assert_in_delta blended.b, original.b, 1.0e-10
      end
    end

    test "Color.CSS.Names.nearest returns the expected named colour" do
      {:ok, {name, _, de}} = Color.CSS.Names.nearest("#ff0000")
      assert name == "red"
      assert_in_delta de, 0.0, 1.0e-6
    end

    test "Color.CSS.Names.lookup accepts atoms and snake case" do
      assert {:ok, {255, 228, 225}} = Color.CSS.Names.lookup(:misty_rose)
      assert {:ok, {255, 228, 225}} = Color.CSS.Names.lookup("Misty Rose")
      assert {:ok, {255, 228, 225}} = Color.CSS.Names.lookup("misty-rose")
    end

    test "Color.new/1 accepts atom CSS names" do
      assert {:ok, srgb} = Color.new(:rebecca_purple)
      assert_in_delta srgb.r, 102 / 255, 1.0e-10
    end

    test "Color.RGB.WorkingSpace CSS name round-trip" do
      assert {:ok, :P3_D65} = Color.RGB.WorkingSpace.from_css_name("display-p3")
      assert Color.RGB.WorkingSpace.to_css_name(:P3_D65) == "display-p3"
    end
  end

  describe "Tier 2 features" do
    test "Color.luminance/1 delegates to Color.Contrast.relative_luminance/1" do
      assert Color.luminance("white") == 1.0
      assert Color.luminance("black") == 0.0
      assert_in_delta Color.luminance("red"), 0.2126, 1.0e-4
    end

    test "Color.sort/2 by luminance" do
      {:ok, sorted} = Color.sort(["white", "black", "#888"], by: :luminance)
      assert Enum.map(sorted, &Color.SRGB.to_hex/1) == ["#000000", "#888888", "#ffffff"]
    end

    test "Color.sort/2 order: :desc reverses the order" do
      {:ok, sorted} = Color.sort(["white", "black", "#888"], by: :luminance, order: :desc)
      assert_in_delta List.first(sorted).r, 1.0, 1.0e-10
    end

    test "Color.sort/2 by lightness uses Lab L*" do
      {:ok, sorted} = Color.sort(["red", "green", "blue"], by: :lightness)

      lightnesses =
        Enum.map(sorted, fn c ->
          {:ok, lab} = Color.convert(c, Color.Lab)
          lab.l
        end)

      assert lightnesses == Enum.sort(lightnesses)
    end

    test "Color.sort/2 with custom function" do
      # Sort by blue channel descending.
      {:ok, sorted} = Color.sort(["red", "blue", "green"], by: fn c -> -c.b end)
      assert_in_delta List.first(sorted).b, 1.0, 1.0e-10
    end

    test "Color.sort/2 returns an error for an unknown :by preset" do
      assert {:error, %Color.UnknownSortKeyError{key: :nonsense} = error} =
               Color.sort(["red"], by: :nonsense)

      assert Exception.message(error) =~ "Unknown sort key"
    end

    test "convert_many returns the first error and keeps the order of successes" do
      assert {:error, %Color.UnknownColorNameError{name: "notacolor"}} =
               Color.convert_many(["red", "notacolor", "nope"], Color.Lab)

      assert {:error, %Color.UnknownColorNameError{name: "notacolor"}} =
               Color.convert_many(["red", "notacolor"], Color.RGB, :SRGB)

      assert {:ok, []} = Color.convert_many([], Color.Lab)

      {:ok, list} = Color.convert_many(["black", "white"], Color.RGB, :SRGB)
      assert Enum.map(list, &Float.round(&1.r, 6)) == [0.0, 1.0]
    end

    test "Color.sort/2 returns an error for an unknown option key or non-keyword options" do
      assert {:error, %Color.InvalidArgumentError{argument: :option, value: :bogus}} =
               Color.sort(["red"], bogus: 1)

      for options <- [nil, :x, [:x], "by", %{by: :hue}] do
        assert {:error, %Color.InvalidArgumentError{argument: :options}} =
                 Color.sort(["red"], options)
      end

      assert {:ok, [_, _]} = Color.sort(["white", "black"], by: :lightness, order: :desc)
    end

    test "convert_many returns an error for an improper list" do
      for improper <- [["red" | "x"], ["red", "blue" | :x], [[1.0, 0.0, 0.0] | "x"]] do
        assert {:error, %Color.InvalidArgumentError{argument: :colors}} =
                 Color.convert_many(improper, Color.Lab)

        assert {:error, %Color.InvalidArgumentError{argument: :colors}} =
                 Color.convert_many(improper, Color.RGB, :SRGB)
      end

      assert {:ok, [_]} = Color.convert_many(MapSet.new(["red"]), Color.Lab)
    end

    test "Color.sort/2 returns an error for an improper list" do
      assert {:error, %Color.InvalidArgumentError{argument: :colors}} =
               Color.sort(["red" | "blue"])
    end

    test "Color.sort/2 returns an error for a bad :order or a non-list input" do
      assert {:error, %Color.InvalidArgumentError{argument: :order, value: :up}} =
               Color.sort(["red", "blue"], order: :up)

      for input <- [nil, "red", %{}, :red] do
        assert {:error, %Color.InvalidArgumentError{argument: :colors}} = Color.sort(input)
      end

      assert {:ok, [_, _]} = Color.sort(["red", "blue"], order: :desc)
    end

    test "rendering intent :absolute_colorimetric bypasses chromatic adaptation" do
      # Lab tagged D50 vs D65 should give different sRGB with the
      # default :relative_colorimetric intent but identical sRGB with
      # :absolute_colorimetric (because the XYZ values are the same,
      # just differently-interpreted).
      lab = %Color.Lab{l: 50.0, a: 20.0, b: -10.0, illuminant: :D50}

      {:ok, rel} = Color.convert(lab, Color.SRGB)
      {:ok, abs} = Color.convert(lab, Color.SRGB, intent: :absolute_colorimetric)

      # They should differ because one adapts D50 → D65 and the other doesn't.
      refute_in_delta rel.r, abs.r, 1.0e-4
    end

    test "rendering intent :perceptual gamut-maps Display P3 into sRGB" do
      p3_red = %Color.RGB{r: 1.0, g: 0.0, b: 0.0, working_space: :P3_D65}

      {:ok, mapped} = Color.convert(p3_red, Color.SRGB, intent: :perceptual)
      assert Color.Gamut.in_gamut?(mapped, :SRGB)

      # Without the intent, the sRGB result is out-of-gamut (r > 1).
      {:ok, clipped_linear} = Color.convert(p3_red, Color.RGB, :SRGB)
      refute clipped_linear.r <= 1.0 + 1.0e-5
    end

    test "rendering intent :perceptual into Color.RGB works" do
      p3_red = %Color.RGB{r: 1.0, g: 0.0, b: 0.0, working_space: :P3_D65}

      {:ok, %Color.RGB{working_space: :SRGB} = mapped} =
        Color.convert(p3_red, Color.RGB, :SRGB, intent: :perceptual)

      assert mapped.r <= 1.0 + 1.0e-5
      assert mapped.g >= -1.0e-5
      assert mapped.b >= -1.0e-5
    end

    test "gamut-mapping intents into Color.RGB return linear RGB in every working space" do
      in_gamut = %Color.Lab{l: 50.0, a: 20.0, b: -30.0}
      out_of_gamut = %Color.Oklch{l: 0.7, c: 0.35, h: 150.0}

      for working_space <- [:SRGB, :Adobe, :Apple, :Rec2020, :P3_D65, :ProPhoto],
          intent <- [:perceptual, :saturation],
          source <- [in_gamut, out_of_gamut] do
        assert {:ok, %Color.RGB{working_space: ^working_space} = mapped} =
                 Color.convert(source, Color.RGB, working_space, intent: intent)

        assert Color.convert_many([source], Color.RGB, working_space, intent: intent) ==
                 {:ok, [mapped]}

        for channel <- [mapped.r, mapped.g, mapped.b] do
          assert channel >= 0.0 and channel <= 1.0
        end
      end
    end

    test "gamut mapping a linear RGB color agrees with the colorimetric result in gamut" do
      in_gamut = %Color.Lab{l: 50.0, a: 20.0, b: -30.0}

      {:ok, colorimetric} = Color.convert(in_gamut, Color.RGB, :SRGB)
      {:ok, mapped} = Color.convert(in_gamut, Color.RGB, :SRGB, intent: :perceptual)

      assert mapped == colorimetric
    end

    test "Color.Gamut.to_gamut/3 still returns the companded struct for companded spaces" do
      color = %Color.Oklch{l: 0.7, c: 0.35, h: 150.0}

      assert {:ok, %Color.SRGB{}} = Color.Gamut.to_gamut(color, :SRGB)
      assert {:ok, %Color.AdobeRGB{}} = Color.Gamut.to_gamut(color, :Adobe)
      assert {:ok, %Color.AppleRGB{}} = Color.Gamut.to_gamut(color, :Apple)
      assert {:ok, %Color.Rec2020{}} = Color.Gamut.to_gamut(color, :Rec2020)
      assert {:ok, %Color.RGB{working_space: :P3_D65}} = Color.Gamut.to_gamut(color, :P3_D65)
      assert {:ok, %Color.SRGB{}} = Color.Gamut.to_gamut(color, :SRGB, method: :clip)
    end

    test "Color.XYZ.apply_bpc/3 is identity when black points match" do
      xyz = %Color.XYZ{x: 0.5, y: 0.4, z: 0.3, illuminant: :D65}
      assert Color.XYZ.apply_bpc(xyz, 0.0, 0.0) == xyz
      assert Color.XYZ.apply_bpc(xyz, 0.05, 0.05) == xyz
    end

    test "Color.XYZ.apply_bpc/3 maps source black to dest black" do
      source_black = %Color.XYZ{x: 0.05, y: 0.05, z: 0.05, illuminant: :D65}
      out = Color.XYZ.apply_bpc(source_black, 0.05, 0.0)
      assert_in_delta out.x, 0.0, 1.0e-12
      assert_in_delta out.y, 0.0, 1.0e-12
      assert_in_delta out.z, 0.0, 1.0e-12
    end

    test "Color.XYZ.apply_bpc/3 keeps the source white fixed" do
      white = %Color.XYZ{x: 1.0, y: 1.0, z: 1.0, illuminant: :D65}
      out = Color.XYZ.apply_bpc(white, 0.05, 0.0)
      assert_in_delta out.x, 1.0, 1.0e-12
      assert_in_delta out.y, 1.0, 1.0e-12
      assert_in_delta out.z, 1.0, 1.0e-12
    end

    test "Color.Spectral emissive SPD → XYZ for every built-in illuminant" do
      expected = %{
        D65: {0.9504, 1.0, 1.0888},
        D50: {0.9642, 1.0, 0.8251},
        A: {1.0985, 1.0, 0.3558},
        E: {1.0, 1.0, 1.0}
      }

      for {name, {ex, ey, ez}} <- expected do
        spd = Color.Spectral.illuminant(name)
        {:ok, xyz} = Color.Spectral.to_xyz(spd, illuminant: name)
        assert_in_delta xyz.x, ex, 1.0e-3, "#{name} x"
        assert_in_delta xyz.y, ey, 1.0e-3, "#{name} y"
        assert_in_delta xyz.z, ez, 1.0e-3, "#{name} z"
      end
    end

    test "Color.Spectral perfect diffuser matches the illuminant's white point" do
      perfect = %Color.Spectral{
        wavelengths: Color.Spectral.Tables.wavelengths(),
        values: List.duplicate(1.0, 81)
      }

      {:ok, d65} = Color.Spectral.reflectance_to_xyz(perfect, :D65)
      assert_in_delta d65.x, 0.9504, 1.0e-3
      assert_in_delta d65.z, 1.0888, 1.0e-3

      {:ok, d50} = Color.Spectral.reflectance_to_xyz(perfect, :D50)
      assert_in_delta d50.x, 0.9642, 1.0e-3
      assert_in_delta d50.z, 0.8251, 1.0e-3
    end

    test "Color.Spectral 10° observer differs from 2° observer" do
      perfect = %Color.Spectral{
        wavelengths: Color.Spectral.Tables.wavelengths(),
        values: List.duplicate(1.0, 81)
      }

      {:ok, xyz2} = Color.Spectral.reflectance_to_xyz(perfect, :D65, observer: 2)
      {:ok, xyz10} = Color.Spectral.reflectance_to_xyz(perfect, :D65, observer: 10)

      # The 10° observer gives different chromaticity because the
      # CMFs are different.
      refute_in_delta xyz2.x, xyz10.x, 1.0e-5
    end

    test "Color.Spectral.metamerism/4 is zero for identical samples" do
      sample = %Color.Spectral{
        wavelengths: Color.Spectral.Tables.wavelengths(),
        values: List.duplicate(0.5, 81)
      }

      {:ok, de} = Color.Spectral.metamerism(sample, sample, :D65, :A)
      assert de == 0.0
    end

    test "Color.Spectral linear resample onto sparser grid" do
      # A sparse 50 nm-spaced source, resampled onto the 5 nm grid.
      sparse = %Color.Spectral{
        wavelengths: [400.0, 500.0, 600.0, 700.0],
        values: [0.0, 1.0, 1.0, 0.0]
      }

      resampled =
        Color.Spectral.resample(sparse, [400.0, 450.0, 500.0, 550.0, 600.0, 650.0, 700.0])

      assert Enum.at(resampled, 0) == 0.0
      assert Enum.at(resampled, 1) == 0.5
      assert Enum.at(resampled, 2) == 1.0
      assert Enum.at(resampled, 4) == 1.0
      assert Enum.at(resampled, 6) == 0.0
    end
  end

  describe "delta_e_2000 Sharma test data" do
    # From Sharma, Wu & Dalal (2005), "The CIEDE2000 Color-Difference
    # Formula: Implementation Notes, Supplementary Test Data, and
    # Mathematical Observations", Table 1.
    @sharma [
      {{50.0, 2.6772, -79.7751}, {50.0, 0.0, -82.7485}, 2.0425},
      {{50.0, 3.1571, -77.2803}, {50.0, 0.0, -82.7485}, 2.8615},
      {{50.0, 2.8361, -74.0200}, {50.0, 0.0, -82.7485}, 3.4412},
      {{50.0, -1.3802, -84.2814}, {50.0, 0.0, -82.7485}, 1.0000},
      {{50.0, -1.1848, -84.8006}, {50.0, 0.0, -82.7485}, 1.0000},
      {{50.0, -0.9009, -85.5211}, {50.0, 0.0, -82.7485}, 1.0000},
      {{50.0, 0.0000, 0.0000}, {50.0, -1.0, 2.0}, 2.3669},
      {{50.0, -1.0, 2.0}, {50.0, 0.0, 0.0}, 2.3669},
      {{50.0, 2.4900, -0.0010}, {50.0, -2.4900, 0.0009}, 7.1792},
      {{50.0, 2.4900, -0.0010}, {50.0, -2.4900, 0.0010}, 7.1792},
      {{50.0, 2.4900, -0.0010}, {50.0, -2.4900, 0.0011}, 7.2195},
      {{50.0, 2.4900, -0.0010}, {50.0, -2.4900, 0.0012}, 7.2195},
      {{50.0, -0.0010, 2.4900}, {50.0, 0.0009, -2.4900}, 4.8045},
      {{50.0, -0.0010, 2.4900}, {50.0, 0.0010, -2.4900}, 4.8045}
    ]

    for {{l1, a1, b1}, {l2, a2, b2}, expected} <- @sharma do
      test "ΔE2000 (#{l1},#{a1},#{b1}) vs (#{l2},#{a2},#{b2}) = #{expected}" do
        lab1 = %Color.Lab{l: unquote(l1), a: unquote(a1), b: unquote(b1)}
        lab2 = %Color.Lab{l: unquote(l2), a: unquote(a2), b: unquote(b2)}
        assert_in_delta Color.Distance.delta_e_2000(lab1, lab2), unquote(expected), 1.0e-4
      end
    end
  end

  describe "Color.Mix and Color.Harmony bad arguments" do
    @valid_mix_spaces [
      Color.Oklab,
      Color.SRGB,
      Color.AdobeRGB,
      Color.XYZ,
      Color.Lab,
      Color.Luv,
      Color.IPT,
      Color.JzAzBz,
      Color.Oklch,
      Color.LCHab,
      Color.LCHuv,
      Color.HSLuv,
      Color.HPLuv,
      Color.HSL,
      Color.HSV
    ]

    test "mix/4 and gradient/4 work in every documented space and hue mode" do
      for space <- @valid_mix_spaces, hue <- [:shorter, :longer, :increasing, :decreasing] do
        assert {:ok, %Color.SRGB{}} = Color.Mix.mix("red", "blue", 0.5, in: space, hue: hue)
        assert {:ok, [_, _, _]} = Color.Mix.gradient("red", "blue", 3, in: space, hue: hue)
      end
    end

    test "mix/4 and gradient/4 return errors for a space they cannot interpolate in" do
      for space <- [Color.CMYK, Color.YCbCr, Color.RGB, Color.Bogus, :oklab, nil, "Oklab"] do
        assert {:error, %Color.InvalidArgumentError{argument: :in, value: ^space}} =
                 Color.Mix.mix("red", "blue", 0.5, in: space)

        assert {:error, %Color.InvalidArgumentError{argument: :in}} =
                 Color.Mix.gradient("red", "blue", 3, in: space)
      end
    end

    test "mix/4 and gradient/4 return errors for a bad hue mode, t or steps" do
      for hue <- [:bogus, nil, "shorter"] do
        assert {:error, %Color.InvalidArgumentError{argument: :hue}} =
                 Color.Mix.mix("red", "blue", 0.5, in: Color.Oklch, hue: hue)
      end

      for t <- [nil, "0.5", :half] do
        assert {:error, %Color.InvalidArgumentError{argument: :t}} =
                 Color.Mix.mix("red", "blue", t)
      end

      for steps <- [1, 0, -3, 2.0, nil, "3"] do
        assert {:error, %Color.InvalidArgumentError{argument: :steps}} =
                 Color.Mix.gradient("red", "blue", steps)
      end
    end

    test "mix/4 returns an error for t outside [0, 1] and accepts its ends" do
      for t <- [2.0, -0.5, 1.0000001, -1, 2] do
        assert {:error, %Color.InvalidArgumentError{argument: :t, value: ^t} = error} =
                 Color.Mix.mix("red", "blue", t)

        assert Exception.message(error) =~ "[0, 1]"
      end

      for t <- [0, 1, 0.0, 1.0, 0.5] do
        assert {:ok, %Color.SRGB{}} = Color.Mix.mix("red", "blue", t)
      end
    end

    test "mix, gradient and harmony functions return errors for bad option lists" do
      calls = [
        {Color.Mix, :mix, ["red", "blue", 0.5]},
        {Color.Mix, :gradient, ["red", "blue", 3]},
        {Color.Harmony, :rotate_hue, ["red", 30]},
        {Color.Harmony, :complementary, ["red"]},
        {Color.Harmony, :analogous, ["red"]},
        {Color.Harmony, :triadic, ["red"]},
        {Color.Harmony, :tetradic, ["red"]},
        {Color.Harmony, :split_complementary, ["red"]}
      ]

      for {module, function, arguments} <- calls do
        for options <- [:x, [1], "in"] do
          assert {:error, %Color.InvalidArgumentError{argument: :options}} =
                   apply(module, function, arguments ++ [options])
        end

        assert {:error, %Color.InvalidArgumentError{argument: :option, value: :bogus}} =
                 apply(module, function, arguments ++ [[bogus: 1]])
      end

      # `:spread` belongs only to the two functions that use it.
      for function <- [:complementary, :triadic, :tetradic] do
        assert {:error, %Color.InvalidArgumentError{argument: :option, value: :spread}} =
                 apply(Color.Harmony, function, ["red", [spread: 10]])
      end

      for function <- [:analogous, :split_complementary] do
        assert {:ok, [_, _, _]} = apply(Color.Harmony, function, ["red", [spread: 10]])

        assert {:error, %Color.InvalidArgumentError{argument: :spread}} =
                 apply(Color.Harmony, function, ["red", [spread: "10"]])
      end
    end

    test "harmony functions return errors for a space with no hue" do
      for space <- [Color.Oklab, Color.SRGB, Color.CMYK, Color.Bogus, nil] do
        assert {:error, %Color.InvalidArgumentError{argument: :in}} =
                 Color.Harmony.rotate_hue("red", 30, in: space)

        for function <- [:complementary, :analogous, :triadic, :tetradic, :split_complementary] do
          assert {:error, %Color.InvalidArgumentError{argument: :in}} =
                   apply(Color.Harmony, function, ["red", [in: space]])
        end
      end
    end

    test "harmony functions return errors for a rotation or spread that is not a number" do
      for value <- [nil, "30", :thirty] do
        assert {:error, %Color.InvalidArgumentError{argument: :degrees}} =
                 Color.Harmony.rotate_hue("red", value)

        assert {:error, %Color.InvalidArgumentError{argument: :spread}} =
                 Color.Harmony.analogous("red", spread: value)

        assert {:error, %Color.InvalidArgumentError{argument: :spread}} =
                 Color.Harmony.split_complementary("red", spread: value)
      end
    end

    test "harmony functions work in every cylindrical space" do
      for space <- [
            Color.Oklch,
            Color.LCHab,
            Color.LCHuv,
            Color.HSLuv,
            Color.HPLuv,
            Color.HSL,
            Color.HSV
          ] do
        assert {:ok, %Color.SRGB{}} = Color.Harmony.rotate_hue("red", 30, in: space)
        assert {:ok, [_, _, _]} = Color.Harmony.triadic("red", in: space)
      end
    end

    test "the error message names the argument and the valid values" do
      {:error, error} = Color.Mix.mix("red", "blue", 0.5, in: Color.CMYK)
      assert Exception.message(error) =~ "Invalid in Color.CMYK. Valid values are"

      {:error, error} = Color.Mix.mix("red", "blue", nil)
      assert Exception.message(error) == "Invalid t nil. Expected a number in [0, 1]"
    end
  end

  describe "a value of the wrong type to a tuple-returning function" do
    @spaces [
      Color.XYZ,
      Color.XyY,
      Color.Lab,
      Color.LCHab,
      Color.Luv,
      Color.LCHuv,
      Color.Oklab,
      Color.Oklch,
      Color.SRGB,
      Color.AdobeRGB,
      Color.AppleRGB,
      Color.Rec2020,
      Color.HSL,
      Color.HSV,
      Color.HSLuv,
      Color.HPLuv,
      Color.CMYK,
      Color.YCbCr,
      Color.JzAzBz,
      Color.ICtCp,
      Color.IPT,
      Color.CAM16UCS
    ]

    test "from_xyz returns an error for a value that is not a Color.XYZ" do
      for space <- @spaces, value <- [nil, :x, %Color.SRGB{r: 1.0, g: 0.0, b: 0.0}] do
        assert {:error, %Color.InvalidColorError{}} = space.from_xyz(value), inspect(space)
      end

      assert {:error, %Color.InvalidColorError{}} = Color.RGB.from_xyz(nil, :SRGB)
    end

    # Each direct conversion between two related spaces, with the struct
    # it takes.
    @direct_conversions [
      {&Color.HSL.from_srgb/1, Color.SRGB},
      {&Color.HSL.to_srgb/1, Color.HSL},
      {&Color.HSV.from_srgb/1, Color.SRGB},
      {&Color.HSV.to_srgb/1, Color.HSV},
      {&Color.CMYK.from_srgb/1, Color.SRGB},
      {&Color.CMYK.to_srgb/1, Color.CMYK},
      {&Color.LCHab.from_lab/1, Color.Lab},
      {&Color.LCHab.to_lab/1, Color.LCHab},
      {&Color.LCHuv.from_luv/1, Color.Luv},
      {&Color.LCHuv.to_luv/1, Color.LCHuv},
      {&Color.Oklch.from_oklab/1, Color.Oklab},
      {&Color.Oklch.to_oklab/1, Color.Oklch},
      {&Color.HSLuv.from_lchuv/1, Color.LCHuv},
      {&Color.HSLuv.to_lchuv/1, Color.HSLuv},
      {&Color.HPLuv.from_lchuv/1, Color.LCHuv},
      {&Color.HPLuv.to_lchuv/1, Color.HPLuv}
    ]

    @bad_channels [nil, "x", :x, 1.0e300, -1.0e300, Integer.pow(10, 400)]
    @parameters [:__struct__, :alpha, :illuminant, :observer_angle]

    # A struct of `space` with every channel 0.5, one struct for each
    # channel and bad value, and one for a bad alpha.
    defp invalid_structs(space) do
      channels = Map.keys(struct(space)) -- @parameters
      valid = struct(space, Enum.map(channels, &{&1, 0.5}))

      bad_channels =
        for channel <- channels, value <- @bad_channels do
          Map.put(valid, channel, value)
        end

      [struct(space), %{valid | alpha: 2} | bad_channels]
    end

    test "from_xyz returns an error for a Color.XYZ that is not valid" do
      for xyz <- invalid_structs(Color.XYZ) do
        for space <- @spaces do
          assert {:error, %_{}} = space.from_xyz(xyz), inspect({space, xyz})
        end

        for working_space <- [:SRGB, :Rec2020] do
          assert {:error, %_{}} = Color.RGB.from_xyz(xyz, working_space)
        end

        assert {:error, %_{}} = Color.YCbCr.from_xyz(xyz, :bt2020)
        assert {:error, %_{}} = Color.ICtCp.from_xyz(xyz, transfer: :hlg)
        assert {:error, %_{}} = Color.XYZ.adapt(xyz, :D50)
      end
    end

    test "a direct conversion returns an error for a struct that is not valid" do
      for {conversion, space} <- @direct_conversions do
        for color <- invalid_structs(space) ++ [nil, "red", %{}, %Color.IPT{}] do
          assert {:error, %_{}} = conversion.(color), inspect({conversion, color})
        end
      end
    end

    test "SRGB.from_name/1 and convert_many/2" do
      assert {:error, %Color.InvalidColorError{}} = Color.SRGB.from_name(1)

      assert {:error, %Color.InvalidArgumentError{argument: :colors}} =
               Color.convert_many(fn -> "red" end, Color.Lab)

      assert {:ok, [%Color.Lab{}, %Color.Lab{}]} =
               ["red"]
               |> Stream.cycle()
               |> Stream.take(2)
               |> Color.convert_many(Color.Lab)
    end

    test "YCbCr.from_xyz/2 returns an error for an unknown variant" do
      xyz = %Color.XYZ{x: 0.4, y: 0.5, z: 0.6, illuminant: :D65, observer_angle: 2}

      assert {:error, %Color.InvalidArgumentError{argument: :variant}} =
               Color.YCbCr.from_xyz(xyz, :bogus)
    end

    test "XYZ.adapt/3, SRGB.parse/1 and RGB.WorkingSpace.from_css_name/1" do
      for value <- [nil, :x, 1] do
        assert {:error, %Color.InvalidColorError{}} = Color.XYZ.adapt(value, :D50)
        assert {:error, %Color.InvalidColorError{}} = Color.SRGB.parse(value)

        assert {:error, %Color.UnknownWorkingSpaceError{}} =
                 Color.RGB.WorkingSpace.from_css_name(value)
      end
    end
  end

  describe "conversions of out-of-range channels" do
    test "a channel larger in magnitude than 1.0e15 is an error, not an overflow" do
      assert {:error, %Color.InvalidColorError{}} =
               Color.convert(%Color.SRGB{r: 1.0e308, g: 0.0, b: 0.0}, Color.Lab)

      assert {:error, %Color.InvalidColorError{}} =
               Color.to_hex(%Color.Lab{l: 1.0e308, a: 1.0e308, b: 0.0})

      assert {:error, %Color.InvalidColorError{}} =
               Color.to_xyz(%Color.Oklch{l: 0.5, c: 1.0e20, h: 30.0})

      assert {:ok, %Color.Lab{}} =
               Color.convert(%Color.SRGB{r: 1.0e5, g: -1.0e5, b: 0.0}, Color.Lab)
    end

    test "every conversion of extreme channels within the bound is an ok or an error" do
      values = [1.0e15, -1.0e15, 1.0e-300, -1.0e-300, 1.0e8, 0, 0.5, -16.0]

      for x <- values, y <- values, z <- values do
        xyz = %Color.XYZ{x: x, y: y, z: z, illuminant: :D65, observer_angle: 2}
        srgb = %Color.SRGB{r: x, g: y, b: z}
        hsl = %Color.HSL{h: x, s: y, l: z}

        for result <- [
              Color.XyY.from_xyz(xyz),
              Color.Lab.from_xyz(xyz),
              Color.LCHuv.from_xyz(xyz),
              Color.CAM16UCS.from_xyz(xyz),
              Color.ICtCp.from_xyz(xyz, transfer: :hlg),
              Color.HSV.from_srgb(srgb),
              Color.HSL.from_srgb(srgb),
              Color.CMYK.from_srgb(srgb),
              Color.HSL.to_srgb(hsl)
            ] do
          assert elem(result, 0) in [:ok, :error]
        end
      end
    end

    test "a color whose XYZ would exceed the bound is an error" do
      # 1.0e15 is a valid channel, but its linear light, about 1.0e36, is not.
      srgb = %Color.SRGB{r: 1.0e15, g: 0.0, b: 0.0}

      assert {:error, %Color.InvalidColorError{reason: "converts to XYZ" <> _}} =
               Color.convert(srgb, Color.Lab)

      assert {:error, %Color.InvalidColorError{}} = Color.to_xyz(srgb)
    end

    test "HSL saturation of an out-of-gamut sRGB with lightness 0 or 1 is 0" do
      assert {:ok, %Color.HSL{s: +0.0, l: 1.0}} =
               Color.convert(%Color.SRGB{r: 1.5, g: 0.5, b: 0.5}, Color.HSL)

      assert {:ok, %Color.HSL{s: +0.0, l: +0.0}} =
               Color.convert(%Color.SRGB{r: 1.0, g: -1.0, b: 0.0}, Color.HSL)

      assert {:ok, %Color.HSL{l: 1.0}} =
               Color.convert(%Color.SRGB{r: 2.0, g: 0.0, b: 0.0}, Color.HSL)
    end

    test "a quotient that would exceed the bound is an error" do
      assert {:error, %Color.InvalidColorError{}} =
               Color.convert(%Color.SRGB{r: -1.0e15, g: -1.0e-300, b: -1.0e15}, Color.HSV)

      assert {:error, %Color.InvalidColorError{}} =
               Color.convert(%Color.XyY{x: -1.0e15, y: -1.0e-300, yY: -1.0e15}, Color.Lab)

      xyz = %Color.XYZ{x: -1.0e15, y: 1.0e15, z: -1.0e-300, illuminant: :D65, observer_angle: 2}
      assert {:error, %Color.InvalidColorError{}} = Color.convert(xyz, Color.XyY)
    end
  end
end
