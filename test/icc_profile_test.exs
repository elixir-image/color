defmodule Color.ICC.ProfileTest do
  @moduledoc """
  Tests for the ICC matrix-profile reader. Since we don't ship any
  ICC files in the repo, the tests build a tiny synthetic profile in
  memory and run the parser over it. The synthetic profile is
  modelled on the sRGB IEC61966-2.1 profile: gamma 2.2 TRCs, sRGB
  primary XYZ values in the PCS (D50).
  """
  use ExUnit.Case, async: true

  alias Color.ICC.Profile

  doctest Color.ICC.Profile

  # The luminance littleCMS gives for a gray of 5, 51 and 128 of 255
  # and for white, whose primaries sum to a luminance of 1.0.
  @littlecms_luminance [
    {1, [2.2, 0.95, 0.05], [0.002756, 0.043299, 0.244196, 1.0]},
    {2, [2.2, 0.92, 0.05, 0.02], [0.022709, 0.060957, 0.249108, 0.955193]},
    {4, [2.4, 0.93, 0.05, 0.0774, 0.04045, 0.01, 0.0102], [0.01171, 0.041255, 0.215121, 0.962655]}
  ]

  # What littleCMS gives for the profiles of `build_cmyk_profile/3`: the
  # ink percentages for `[200, 50, 20]`, white and black, and the Lab of
  # the inks 0/100/100/0 and 10/20/70/30.
  @littlecms_tables [
    {"mft1", "Lab ",
     [
       [42.1073, 55.2941, 68.2460, 81.1780],
       [36.1410, 49.0822, 39.4720, 52.4132],
       [44.7059, 57.7081, 48.2353, 38.4939]
     ], [[44.7059, 19.0, 52.0], [40.4623, 8.1790, 18.4903]]},
    {"mft2", "Lab ",
     [
       [46.5446, 57.4609, 67.5425, 80.6012],
       [37.4945, 50.2373, 40.7034, 53.7621],
       [45.5894, 58.6496, 49.1188, 39.5895]
     ], [[45.7659, 22.1367, 55.5664], [38.8741, 4.5625, 23.8281]]},
    {"mft2", "XYZ ",
     [
       [13.1792, 22.5620, 35.6207, 48.6793],
       [37.5952, 39.3240, 49.4697, 62.5299],
       [8.8823, 21.9409, 34.9996, 48.0583]
     ], [[106.3349, -36.5425, -29.5643], [101.3622, -41.0948, -23.3923]]}
  ]

  # ----------------------------------------------------------------------
  # Synthetic profile builder
  # ----------------------------------------------------------------------

  defp s15(value) when is_number(value) do
    round(value * 65_536)
  end

  defp xyz_tag(x, y, z) do
    <<"XYZ ", 0::32, s15(x)::32-signed, s15(y)::32-signed, s15(z)::32-signed>>
  end

  defp curv_gamma_tag(gamma) do
    # u8Fixed8Number with one entry
    g = round(gamma * 256)
    <<"curv", 0::32, 1::32, g::16>>
  end

  defp para_tag(type, params) do
    body = for param <- params, into: <<>>, do: <<s15(param)::32-signed>>
    <<"para", 0::32, type::16, 0::16, body::binary>>
  end

  # The text starts 28 bytes into the tag, after the one record.
  defp mluc_tag(utf16) do
    <<"mluc", 0::32, 1::32, 12::32, "enUS", byte_size(utf16)::32, 28::32, utf16::binary>>
  end

  defp pad4(binary) do
    case rem(byte_size(binary), 4) do
      0 -> binary
      n -> binary <> :binary.copy(<<0>>, 4 - n)
    end
  end

  # `tags` replaces or adds tag bodies, by signature.
  defp build_synthetic_profile(tags \\ %{}) do
    # The minimal profile we build:
    #   header (128 bytes)
    #   tag table (4 + 12*6)
    #   six tag bodies (rXYZ, gXYZ, bXYZ, rTRC, gTRC, bTRC)

    # sRGB primaries in PCS (D50). Values from the sRGB IEC61966-2.1
    # ICC profile (rounded). The rXYZ, gXYZ, bXYZ tag values are the
    # *columns* of the linear sRGB → PCS XYZ matrix, which is the
    # Bradford-adapted sRGB → D50 matrix.
    r_xyz_body = xyz_tag(0.4360, 0.2225, 0.0139)
    g_xyz_body = xyz_tag(0.3851, 0.7169, 0.0971)
    b_xyz_body = xyz_tag(0.1431, 0.0606, 0.7139)

    # Use simple gamma 2.2 TRCs for testability. (Real sRGB uses a
    # parametric curve; we test that path separately below.)
    trc_body = curv_gamma_tag(2.2)

    bodies =
      Map.merge(
        %{
          "rXYZ" => r_xyz_body,
          "gXYZ" => g_xyz_body,
          "bXYZ" => b_xyz_body,
          "rTRC" => trc_body,
          "gTRC" => trc_body,
          "bTRC" => trc_body
        },
        tags
      )

    assemble(bodies, "RGB ", "XYZ ")
  end

  # A gray profile, with a Generic Gray Profile's gamma of 1.8 unless
  # `curve` is given.
  defp build_gray_profile(pcs, curve \\ curv_gamma_tag(461 / 256)) do
    assemble(%{"kTRC" => curve}, "GRAY", pcs)
  end

  # A CMYK profile with tables on a grid of three steps, whose colors are
  # a fixed pattern that jumps about, so that how a table is interpolated
  # shows in the result.
  defp build_cmyk_profile(type, pcs, tags \\ %{}) do
    %{"A2B0" => table_tag(type, 4, 3), "B2A0" => table_tag(type, 3, 4)}
    |> Map.merge(tags)
    |> assemble("CMYK", pcs)
  end

  defp table_tag(type, inputs, outputs) do
    one = 65_536
    identity = for value <- [one, 0, 0, 0, one, 0, 0, 0, one], into: <<>>, do: <<value::32>>
    count = Integer.pow(3, inputs) * outputs
    colors = for index <- 0..(count - 1), do: rem(index * 37 + 11, 256) / 255
    header = <<type::binary, 0::32, inputs, outputs, 3, 0, identity::binary>>

    # An input curve that bends, and an output curve that does not reach
    # either end.
    case type do
      "mft1" ->
        curve = for i <- 0..255, do: i * i / 65_025
        ramp = for i <- 0..255, do: (10 + i * 0.9) / 255

        header <>
          table_values(curve, inputs, 8) <>
          table_values(colors, 1, 8) <> table_values(ramp, outputs, 8)

      "mft2" ->
        curve = [0.0, 0.1, 0.4, 1.0]

        header <>
          <<4::16, 2::16>> <>
          table_values(curve, inputs, 16) <>
          table_values(colors, 1, 16) <> table_values([0.05, 0.95], outputs, 16)
    end
  end

  defp table_values(values, copies, bits) do
    max = Integer.pow(2, bits) - 1
    copy = for value <- values, into: <<>>, do: <<round(value * max)::size(bits)>>
    :binary.copy(copy, copies)
  end

  defp assemble(bodies, colour_space, pcs) do
    header_size = 128
    tag_count_size = 4
    tag_entry_size = 12
    tag_table_size = tag_count_size + tag_entry_size * map_size(bodies)

    {tags, _, body_blob} =
      Enum.reduce(bodies, {[], header_size + tag_table_size, <<>>}, fn
        {sig, body}, {acc, offset, blob} ->
          padded = pad4(body)
          entry = {sig, offset, byte_size(body)}
          {[entry | acc], offset + byte_size(padded), blob <> padded}
      end)

    tags = Enum.reverse(tags)

    tag_table =
      <<length(tags)::32>> <>
        Enum.reduce(tags, <<>>, fn {sig, offset, size}, acc ->
          acc <> <<sig::binary, offset::32, size::32>>
        end)

    profile_size = header_size + tag_table_size + byte_size(body_blob)

    header = build_header(profile_size, colour_space, pcs)

    header <> tag_table <> body_blob
  end

  defp build_header(profile_size, colour_space, pcs) do
    # Header: profile_size(4), CMM(4), version(4), class(4),
    # colour_space(4), pcs(4), date(12), magic(4), platform(4),
    # flags(4), manufacturer(4), model(4), attributes(8),
    # rendering_intent(4), illuminant(12), creator(4), id(16),
    # reserved(28). Total: 128 bytes.

    <<profile_size::32, "lcms", 4::8, 0::8, 0::16, "scnr", colour_space::binary, pcs::binary,
      0::96, "acsp", "APPL", 0::32, "ELXR", 0::32, 0::64, 0::32, 0::96, 0::32, 0::128, 0::224>>
  end

  # ----------------------------------------------------------------------
  # Tests
  # ----------------------------------------------------------------------

  test "parses a synthetic minimal matrix profile" do
    profile_binary = build_synthetic_profile()
    {:ok, profile} = Profile.parse(profile_binary)

    assert profile.class == :input
    assert profile.colour_space == :rgb
    assert profile.pcs == :xyz
    assert profile.version == "4.0"

    # Matrix should be the column-XYZ values we wrote.
    [[m11, m12, m13], [m21, m22, m23], [m31, m32, m33]] = profile.matrix
    assert_in_delta m11, 0.4360, 1.0e-4
    assert_in_delta m12, 0.3851, 1.0e-4
    assert_in_delta m13, 0.1431, 1.0e-4
    assert_in_delta m21, 0.2225, 1.0e-4
    assert_in_delta m22, 0.7169, 1.0e-4
    assert_in_delta m23, 0.0606, 1.0e-4
    assert_in_delta m31, 0.0139, 1.0e-4
    assert_in_delta m32, 0.0971, 1.0e-4
    assert_in_delta m33, 0.7139, 1.0e-4

    assert {:gamma, gamma} = profile.trc.r
    assert_in_delta gamma, 2.2, 0.01
  end

  test "to_xyz / from_xyz round-trip with the synthetic profile" do
    profile_binary = build_synthetic_profile()
    {:ok, profile} = Profile.parse(profile_binary)

    inputs = [
      {0.5, 0.25, 0.75},
      {1.0, 1.0, 1.0},
      {0.0, 0.0, 0.0},
      {0.7, 0.5, 0.3}
    ]

    for {r, g, b} <- inputs do
      xyz = Profile.to_xyz(profile, {r, g, b})
      {ro, go, bo} = Profile.from_xyz(profile, xyz)

      assert_in_delta ro, r, 1.0e-3
      assert_in_delta go, g, 1.0e-3
      assert_in_delta bo, b, 1.0e-3
    end
  end

  test "rejects a binary that is too short" do
    assert {:error, %Color.ICC.ParseError{reason: :too_short}} =
             Profile.parse(<<0::32>>)
  end

  test "rejects a binary that is missing the acsp magic" do
    bad = :binary.copy(<<0>>, 200)
    assert {:error, %Color.ICC.ParseError{reason: :bad_header}} = Profile.parse(bad)
  end

  test "rejects a colour space it does not read" do
    profile_binary = build_synthetic_profile()
    <<header_until_cs::binary-size(16), "RGB ", rest::binary>> = profile_binary
    bad = header_until_cs <> "HSV " <> rest

    assert {:error, %Color.ICC.ParseError{reason: :unsupported_profile}} =
             Profile.parse(bad)
  end

  test "rejects a profile that is missing one of the required tags" do
    # Build a profile with only 5 of the 6 required tags by truncating
    # the tag table count.
    profile_binary = build_synthetic_profile()
    <<header::128-bytes, _count::32, rest::binary>> = profile_binary
    bad = header <> <<5::32>> <> :binary.part(rest, 0, 5 * 12 + byte_size(rest) - 6 * 12)

    assert {:error, %Color.ICC.ParseError{reason: :missing_tag}} = Profile.parse(bad)
  end

  test "load/1 returns File.Error for a missing path" do
    assert {:error, %File.Error{reason: :enoent}} =
             Profile.load("/nonexistent/profile.icc")
  end

  test "load/1 with a path that is not a string is an error" do
    for path <- [nil, :x, 1] do
      assert {:error, %Color.InvalidArgumentError{argument: :path}} = Profile.load(path)
    end
  end

  describe "parametric curves" do
    defp profile_with_curve(type, params) do
      curve = para_tag(type, params)
      tags = %{"rTRC" => curve, "gTRC" => curve, "bTRC" => curve}
      {:ok, profile} = Profile.parse(build_synthetic_profile(tags))
      profile
    end

    test "of types 1, 2 and 4 give the luminance littleCMS does" do
      for {type, params, luminances} <- @littlecms_luminance do
        profile = profile_with_curve(type, params)

        for {value, luminance} <- Enum.zip([5, 51, 128, 255], luminances) do
          gray = value / 255
          {_, y, _} = Profile.to_xyz(profile, {gray, gray, gray})
          assert_in_delta y, luminance, 2.0e-5, "type #{type} at #{value}"
        end
      end
    end

    test "of type 4 with no offsets are the same as type 3" do
      params = [2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045]
      type_3 = profile_with_curve(3, params)
      type_4 = profile_with_curve(4, params ++ [0, 0])

      for rgb <- [{0.0, 0.02, 0.04}, {0.05, 0.5, 1.0}] do
        xyz = Profile.to_xyz(type_3, rgb)
        assert Profile.to_xyz(type_4, rgb) == xyz
        assert Profile.from_xyz(type_4, xyz) == Profile.from_xyz(type_3, xyz)
      end
    end

    test "of every type round-trip" do
      curves = [
        {0, [2.2]},
        {1, [2.2, 0.95, 0.05]},
        {2, [2.2, 0.92, 0.05, 0.02]},
        {3, [2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045]},
        {4, [2.4, 0.93, 0.05, 0.0774, 0.04045, 0.01, 0.0102]}
      ]

      for {type, params} <- curves, rgb <- [{0.0, 0.01, 0.03}, {0.05, 0.5, 1.0}] do
        profile = profile_with_curve(type, params)
        {r, g, b} = Profile.from_xyz(profile, Profile.to_xyz(profile, rgb))
        {r0, g0, b0} = rgb
        assert_in_delta r, r0, 1.0e-4
        assert_in_delta g, g0, 1.0e-4
        assert_in_delta b, b0, 1.0e-4
      end
    end

    test "with a flat start give the lowest value for a color below it" do
      profile = profile_with_curve(4, [2.0, 1, 0, 0, 0.1, 0.1, 0.1])
      assert Profile.from_xyz(profile, {0.0, 0.0, 0.0}) == {0.0, 0.0, 0.0}
    end
  end

  describe "from_color/2" do
    # The primaries and the curve of Apple's Display P3 profile.
    defp display_p3 do
      curve = para_tag(3, [2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045])

      {:ok, profile} =
        %{
          "rXYZ" => xyz_tag(0.51512, 0.2412, -0.00105),
          "gXYZ" => xyz_tag(0.29198, 0.69225, 0.04189),
          "bXYZ" => xyz_tag(0.1571, 0.06657, 0.78407),
          "rTRC" => curve,
          "gTRC" => curve,
          "bTRC" => curve
        }
        |> build_synthetic_profile()
        |> Profile.parse()

      profile
    end

    defp bytes(profile, color) do
      {:ok, values} = Profile.from_color(profile, color)
      Enum.map(values, &round(&1 * 255))
    end

    test "gives the values littleCMS does" do
      colors = [
        {[200, 50, 20], [184, 63, 37]},
        {:red, [234, 51, 35]},
        {:lime, [117, 251, 76]},
        {:blue, [0, 0, 245]},
        {:white, [255, 255, 255]},
        {:black, [0, 0, 0]}
      ]

      for {color, expected} <- colors do
        assert bytes(display_p3(), color) == expected
      end
    end

    test "takes every form of a color" do
      {:ok, lab} = Color.convert(:red, Color.Lab)
      {:ok, oklch} = Color.convert(:red, Color.Oklch)
      {:ok, d50} = Color.convert(:red, Color.XYZ)
      {:ok, d50} = Color.XYZ.adapt(d50, :D50)

      for color <- ["#ff0000", "red", [255, 0, 0], [1.0, 0.0, 0.0, 0.5], lab, oklch, d50] do
        assert bytes(display_p3(), color) == [234, 51, 35]
      end
    end

    test "keeps the gamut of a color that sRGB cannot hold" do
      assert bytes(display_p3(), "color(display-p3 1 0 0)") == [255, 0, 0]
      assert bytes(display_p3(), "color(display-p3 0 1 0)") == [0, 255, 0]
    end

    test "clips a color outside the profile to unit floats" do
      for color <- ["color(rec2020 0 1 0)", "oklch(1.2 0.4 30)", "lab(-20 0 0)"] do
        assert {:ok, [_, _, _] = values} = Profile.from_color(display_p3(), color)
        assert Enum.all?(values, &(is_float(&1) and &1 >= 0.0 and &1 <= 1.0))
      end
    end

    test "is an error for a value that is not a color" do
      for color <- [nil, :nope, "#zz", [], [300, 0, 0], %{}, %Color.SRGB{}] do
        assert {:error, exception} = Profile.from_color(display_p3(), color)
        assert is_exception(exception)
      end
    end

    test "is an error for a value that is not a parsed profile" do
      for profile <- [nil, %{}, %Profile{}] do
        assert {:error, %Color.InvalidArgumentError{argument: :profile}} =
                 Profile.from_color(profile, :red)
      end
    end

    test "gives the edge of a flat part of a curve, on every channel" do
      # Black for the first third of the range, white for the last.
      curve =
        <<"curv", 0::32, 7::32, 0::16, 0::16, 0::16, 32_768::16, 65_535::16, 65_535::16,
          65_535::16>>

      tags = %{"rTRC" => curve, "gTRC" => curve, "bTRC" => curve}
      {:ok, profile} = Profile.parse(build_synthetic_profile(tags))

      for {color, expected} <- [black: 2 / 6, white: 4 / 6] do
        {:ok, values} = Profile.from_color(profile, color)

        for value <- values do
          assert_in_delta value, expected, 1.0e-3
        end
      end
    end
  end

  describe "srgb?/1" do
    defp srgb_profile(curve) do
      tags = %{
        "bXYZ" => xyz_tag(0.1431, 0.0606, 0.7141),
        "rTRC" => curve,
        "gTRC" => curve,
        "bTRC" => curve
      }

      {:ok, profile} = Profile.parse(build_synthetic_profile(tags))
      profile
    end

    defp srgb_curve do
      para_tag(3, [2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045])
    end

    defp srgb_table(count) do
      entries =
        for i <- 0..(count - 1), into: <<>> do
          linear = Color.Conversion.Lindbloom.srgb_inverse_compand(i / (count - 1))
          <<round(linear * 65_535)::16>>
        end

      <<"curv", 0::32, count::32, entries::binary>>
    end

    # The furthest any channel of a color moves, in 8-bit steps, over
    # every value of one channel with the other two at 0 or 255.
    defp furthest_move(profile) do
      colors =
        for a <- 0..255,
            b <- [0, 255],
            c <- [0, 255],
            color <- [[a, b, c], [b, a, c], [b, c, a]] do
          color
        end

      moves =
        for color <- colors do
          {:ok, values} = Profile.from_color(profile, color)
          Enum.zip_with(values, color, &abs(&1 * 255 - &2))
        end

      moves
      |> List.flatten()
      |> Enum.max()
    end

    test "is true for sRGB, whatever the form of its curve" do
      for curve <- [srgb_curve(), srgb_table(1024), srgb_table(4096)] do
        assert Profile.srgb?(srgb_profile(curve))
      end
    end

    test "is false for other primaries and other curves" do
      refute Profile.srgb?(display_p3())

      for curve <- [curv_gamma_tag(2.2), curv_gamma_tag(1.8), curv_gamma_tag(1), srgb_table(16)] do
        refute Profile.srgb?(srgb_profile(curve))
      end
    end

    test "agrees with from_color/2 on how far a color moves" do
      # Curves a little off sRGB, on both sides of the limit.
      for gamma <- [2.36, 2.38, 2.39, 2.4, 2.41, 2.42, 2.44] do
        curve = para_tag(3, [gamma, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045])
        profile = srgb_profile(curve)
        assert Profile.srgb?(profile) == furthest_move(profile) <= 1.0, "gamma #{gamma}"
      end
    end

    test "is false for a gray profile and for a value that is not a profile" do
      {:ok, gray} = Profile.parse(build_gray_profile("XYZ ", srgb_curve()))

      for other <- [gray, nil, %{}, %Profile{}, "sRGB"] do
        refute Profile.srgb?(other)
      end
    end
  end

  describe "a gray profile" do
    test "has one curve and no matrix" do
      assert {:ok, %Profile{colour_space: :grey, pcs: :xyz, matrix: nil, trc: %{k: curve}}} =
               Profile.parse(build_gray_profile("XYZ "))

      assert {:gamma, 1.80078125} = curve
    end

    test "gives the values littleCMS does, for an XYZ and a Lab connection space" do
      colors = [:red, :lime, [200, 50, 20], [128, 128, 128], :white, :black]

      expected = [
        {"XYZ ", [110.684, 211.971, 89.511, 108.842, 255.0, 0.0]},
        {"Lab ", [181.646, 237.255, 165.435, 180.333, 255.0, 0.0]}
      ]

      for {pcs, values} <- expected do
        {:ok, profile} = Profile.parse(build_gray_profile(pcs))

        for {color, value} <- Enum.zip(colors, values) do
          assert {:ok, [gray]} = Profile.from_color(profile, color)
          assert_in_delta gray * 255, value, 0.02
        end
      end
    end

    test "round-trips through XYZ, and white is the D50 white" do
      for pcs <- ["XYZ ", "Lab "] do
        {:ok, profile} = Profile.parse(build_gray_profile(pcs))
        assert {x, y, z} = Profile.to_xyz(profile, {1.0})
        assert_in_delta x, 0.9642, 1.0e-9
        assert_in_delta y, 1.0, 1.0e-9
        assert_in_delta z, 0.8249, 1.0e-9

        for value <- [0.0, 0.02, 0.5, 1.0] do
          assert {gray} = Profile.from_xyz(profile, Profile.to_xyz(profile, {value}))
          assert_in_delta gray, value, 1.0e-9
        end
      end
    end

    test "with no curve, or a damaged one, is an error" do
      no_curve = assemble(%{"wtpt" => xyz_tag(0.9642, 1, 0.8249)}, "GRAY", "XYZ ")
      assert {:error, %Color.ICC.ParseError{reason: :missing_tag}} = Profile.parse(no_curve)

      for pcs <- ["XYZ ", "Lab "], curve <- [para_tag(0, [0]), curv_gamma_tag(0), "curv"] do
        assert {:error, %Color.ICC.ParseError{reason: :bad_trc_tag}} =
                 Profile.parse(build_gray_profile(pcs, curve))
      end
    end
  end

  describe "a CMYK profile" do
    test "converts colors to inks, and inks to XYZ, as littleCMS does" do
      for {type, pcs, inks, labs} <- @littlecms_tables do
        {:ok, profile} = Profile.parse(build_cmyk_profile(type, pcs))
        assert %Profile{colour_space: :cmyk, matrix: nil, trc: nil, tables: %{}} = profile

        for {color, expected} <- Enum.zip([[200, 50, 20], :white, :black], inks) do
          assert {:ok, [_, _, _, _] = values} = Profile.from_color(profile, color)

          for {value, percent} <- Enum.zip(values, expected) do
            assert_in_delta value * 100, percent, 0.03
          end
        end

        for {channels, lab} <- Enum.zip([{0.0, 1.0, 1.0, 0.0}, {0.1, 0.2, 0.7, 0.3}], labs) do
          {l, a, b} =
            profile
            |> Profile.to_xyz(channels)
            |> Color.Conversion.Lindbloom.xyz_to_lab({0.9642, 1.0, 0.8249})

          for {value, expected} <- Enum.zip([l, a, b], lab) do
            assert_in_delta value, expected, 0.02
          end
        end
      end
    end

    test "never reads outside its tables" do
      {:ok, profile} = Profile.parse(build_cmyk_profile("mft2", "Lab "))

      for color <- ["lab(50 -300 300)", "color(xyz 9 -9 9)", "color(rec2020 0 1 0)"] do
        assert {:ok, [_, _, _, _] = values} = Profile.from_color(profile, color)
        assert Enum.all?(values, &(&1 >= 0.0 and &1 <= 1.0))
      end

      assert {_, _, _} = Profile.to_xyz(profile, {-1.0, 2.0, 0, 1})
    end

    test "uses the relative colorimetric tables when it has them" do
      # Of the right size, and all zero: no ink, whatever the color.
      <<header::52-bytes, rest::binary>> = table_tag("mft2", 3, 4)
      no_ink = header <> :binary.copy(<<0>>, byte_size(rest))

      {:ok, profile} = Profile.parse(build_cmyk_profile("mft2", "Lab ", %{"B2A1" => no_ink}))
      assert Profile.from_color(profile, :red) == {:ok, [0.0, 0.0, 0.0, 0.0]}
    end

    test "with a damaged table is an error" do
      table = table_tag("mft1", 3, 4)

      damaged = [
        binary_part(table, 0, byte_size(table) - 1),
        binary_part(table, 0, 40),
        table_tag("mft1", 3, 3),
        "mft2"
      ]

      for tag <- damaged do
        profile = build_cmyk_profile("mft1", "Lab ", %{"B2A0" => tag})

        assert {:error, %Color.ICC.ParseError{reason: :bad_table_tag} = error} =
                 Profile.parse(profile)

        assert Exception.message(error) =~ "table"
      end
    end

    test "with tables of another kind, or none, is an unsupported profile" do
      newer = %{"A2B0" => <<"mAB ", 0::224>>, "B2A0" => <<"mBA ", 0::224>>}

      profiles = [
        assemble(newer, "CMYK", "Lab "),
        assemble(newer, "RGB ", "XYZ "),
        assemble(%{"wtpt" => xyz_tag(0.9642, 1, 0.8249)}, "CMYK", "Lab ")
      ]

      for profile <- profiles do
        assert {:error, %Color.ICC.ParseError{reason: :unsupported_profile}} =
                 Profile.parse(profile)
      end
    end

    test "is not sRGB" do
      {:ok, profile} = Profile.parse(build_cmyk_profile("mft1", "Lab "))
      refute Profile.srgb?(profile)
    end
  end

  test "an RGB profile with newer tables and a matrix is read from its matrix" do
    tags = %{"A2B0" => <<"mAB ", 0::224>>, "B2A0" => <<"mBA ", 0::224>>}

    assert {:ok, %Profile{tables: nil, matrix: [_, _, _]}} =
             Profile.parse(build_synthetic_profile(tags))
  end

  # littleCMS refuses these, so a profile that is read here can be used
  # there.
  describe "the header and tag table" do
    defp replace(binary, offset, value) do
      size = byte_size(value)
      <<before::binary-size(^offset), _::binary-size(^size), rest::binary>> = binary
      before <> value <> rest
    end

    test "give the version, and one later than 4.4 is an error" do
      versions = [{<<2, 0x10>>, "2.1"}, {<<4, 0x23>>, "4.2"}, {<<4, 0x40>>, "4.4"}]

      for {bytes, version} <- versions do
        assert {:ok, %Profile{version: ^version}} =
                 Profile.parse(replace(build_synthetic_profile(), 8, bytes))
      end

      for version <- [<<4, 0x41>>, <<5, 0>>, <<255, 0>>] do
        assert {:error, %Color.ICC.ParseError{reason: :bad_header}} =
                 Profile.parse(replace(build_synthetic_profile(), 8, version))
      end
    end

    test "with an unknown device class is an error" do
      for class <- ["scnr", "mntr", "prtr", "spac", <<0::32>>] do
        assert {:ok, %Profile{}} = Profile.parse(replace(build_synthetic_profile(), 12, class))
      end

      assert {:error, %Color.ICC.ParseError{reason: :bad_header}} =
               Profile.parse(replace(build_synthetic_profile(), 12, "scn "))
    end

    test "of a device link, abstract or named color profile is unsupported" do
      for class <- ["link", "abst", "nmcl"],
          profile <- [build_synthetic_profile(), build_cmyk_profile("mft1", "Lab ")] do
        assert {:error, %Color.ICC.ParseError{reason: :unsupported_profile}} =
                 Profile.parse(replace(profile, 12, class))
      end
    end

    test "leave out tags that are past the size in the header" do
      profile = build_synthetic_profile()
      size = byte_size(profile)

      assert {:ok, %Profile{}} = Profile.parse(replace(profile, 0, <<size + 1::32>>))
      assert {:ok, %Profile{}} = Profile.parse(replace(profile, 0, <<0xFFFFFFFF::32>>))

      for size <- [0, 128, size - 5] do
        assert {:error, %Color.ICC.ParseError{reason: :missing_tag}} =
                 Profile.parse(replace(profile, 0, <<size::32>>))
      end
    end

    test "with a repeated tag, or more than 100, is an error" do
      <<_::132-bytes, first::4-bytes, _::binary>> = profile = build_synthetic_profile()
      many = for index <- 1..101, into: %{}, do: {<<"t", index::24>>, <<"text", 0::32>>}

      for damaged <- [replace(profile, 144, first), build_synthetic_profile(many)] do
        assert {:error, %Color.ICC.ParseError{reason: :bad_tag_table} = error} =
                 Profile.parse(damaged)

        assert Exception.message(error) =~ "tag table"
      end
    end
  end

  describe "a damaged profile" do
    # The `para`, `mluc` and LUT readers are all in use in these two.
    defp whole_profiles do
      srgb_curve = para_tag(3, [2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045])
      lut = <<"curv", 0::32, 3::32, 0::16, 16_000::16, 65_535::16>>
      description = mluc_tag(:unicode.characters_to_binary("Test é", :utf8, {:utf16, :big}))
      ascii = <<"desc", 0::32, 5::32, "Test", 0>>

      [
        build_synthetic_profile(%{
          "rTRC" => srgb_curve,
          "gTRC" => srgb_curve,
          "bTRC" => srgb_curve,
          "desc" => description,
          "wtpt" => xyz_tag(0.9505, 1.0, 1.0891)
        }),
        build_synthetic_profile(%{"rTRC" => lut, "gTRC" => lut, "desc" => ascii})
      ]
    end

    # A profile that parses also converts, whatever its curves and
    # matrix hold.
    defp assert_usable_or_error(binary) do
      case Profile.parse(binary) do
        {:ok, profile} ->
          assert {:ok, [_, _, _]} = Profile.from_color(profile, :lime)
          assert is_boolean(Profile.srgb?(profile))
          assert String.valid?(profile.description)
          assert {_, _, _} = profile.white_point

          for value <- [0.0, 0.01, 0.5, 1.0] do
            assert {_, _, _} = Profile.to_xyz(profile, {value, value, value})
            assert {_, _, _} = Profile.from_xyz(profile, {value, value, value})
            assert {_, _, _} = Profile.from_xyz(profile, {-value, value, 2 * value})
          end

        {:error, exception} ->
          assert %Color.ICC.ParseError{} = exception
          assert is_binary(Exception.message(exception))
      end
    end

    test "is an error or a usable profile when cut short at any byte" do
      for binary <- whole_profiles(), size <- 0..byte_size(binary) do
        binary
        |> binary_part(0, size)
        |> assert_usable_or_error()
      end
    end

    test "is an error or a usable profile with any field altered" do
      values = [0, 1, 2, 0x10000, 0x7FFFFFFF, 0x80000000, 0xFFFF0000, 0xFFFFFFFF]

      for binary <- whole_profiles(),
          offset <- 0..(byte_size(binary) - 4)//2,
          value <- values do
        <<before::binary-size(^offset), _::32, rest::binary>> = binary
        assert_usable_or_error(<<before::binary, value::32, rest::binary>>)
      end
    end

    test "with a curve that has no inverse is an error" do
      curves = [
        curv_gamma_tag(0),
        para_tag(0, [0]),
        para_tag(0, [-1]),
        para_tag(1, [2.4, 0, 0]),
        para_tag(2, [2.4, -1, 1, 0]),
        <<"curv", 0::32, 3::32, 65_535::16, 30_000::16, 0::16>>,
        para_tag(3, [2.4, 0, 0.05, 0.08, 0.04])
      ]

      for curve <- curves do
        assert {:error, %Color.ICC.ParseError{reason: :bad_trc_tag}} =
                 Profile.parse(build_synthetic_profile(%{"gTRC" => curve}))
      end
    end

    test "with an unknown curve type or too few curve entries is an error" do
      curves = [
        para_tag(5, [1, 1, 1, 1, 1, 1, 1]),
        para_tag(3, [2.4, 1]),
        <<"curv", 0::32, 0xFFFFFFFF::32, 0::16, 65_535::16>>
      ]

      for curve <- curves do
        assert {:error, %Color.ICC.ParseError{reason: :bad_trc_tag}} =
                 Profile.parse(build_synthetic_profile(%{"bTRC" => curve}))
      end
    end

    test "with primaries that have no inverse is an error" do
      profile = build_synthetic_profile(%{"gXYZ" => xyz_tag(0.4360, 0.2225, 0.0139)})

      assert {:error, %Color.ICC.ParseError{reason: :singular_matrix} = error} =
               Profile.parse(profile)

      assert Exception.message(error) =~ "no inverse"
    end

    test "with an unreadable white point has the D50 white" do
      for tag <- [<<"XYZ ", 0::32>>, curv_gamma_tag(1), <<>>] do
        assert {:ok, profile} = Profile.parse(build_synthetic_profile(%{"wtpt" => tag}))
        assert profile.white_point == {0.9642, 1.0, 0.8249}
      end
    end

    test "with an unreadable description has an empty one" do
      descriptions = [
        mluc_tag(<<0xD800::16, 0x0041::16>>),
        mluc_tag(<<0x00>>),
        <<"mluc", 0::32, 0::32, 12::32>>,
        <<"desc", 0::32, 0xFFFFFFFF::32, "Test">>,
        <<"desc", 0::32, 4::32, "T", 0xE9, "s", 0>>
      ]

      for description <- descriptions do
        assert {:ok, profile} = Profile.parse(build_synthetic_profile(%{"desc" => description}))
        assert profile.description == ""
      end
    end
  end
end
