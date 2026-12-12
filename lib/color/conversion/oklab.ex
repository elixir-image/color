defmodule Color.Conversion.Oklab do
  @moduledoc """
  Pure math for the Oklab perceptual color space, published by
  Björn Ottosson in 2020 (https://bottosson.github.io/posts/oklab/).

  Oklab is defined relative to CIE XYZ under the D65 reference white
  with `Y` on the `[0, 1]` scale. If you have an `XYZ` tagged with a
  different illuminant, chromatically adapt it to D65 before using
  these functions — they do not adapt automatically.

  The matrices are derived at compile time so that the library's own
  sRGB white maps to exactly `L = 1, a = b = 0`, and every gray to
  `a = b = 0`, to within `1 × 10⁻¹⁰`. See the comments on the module
  attributes for how and why.

  The pipeline is:

      XYZ ──M1──▶ LMS ──∛──▶ LMS' ──M2──▶ Oklab

  with `M1` the D65 Hunt-Pointer-Estevez-like matrix and `M2` the final
  linear projection. The functions here are the inverse of each other
  to double precision.

  """

  alias Color.Conversion.Lindbloom

  # Why these matrices are computed rather than copied.
  #
  # Ottosson published Oklab with ten-digit matrices: an XYZ -> LMS
  # matrix (M1) and an LMS' -> Oklab matrix (M2). His M1 assumes a D65
  # white of roughly (0.9505, 1.0, 1.0883), while the library's sRGB
  # white is Lindbloom's (0.95047, 1.0, 1.08883), and ten digits leave
  # M2's achromatic rows a few 1e-8 away from summing to zero. Together
  # these put white at an Oklch chroma of 8.7e-5 instead of zero, so
  # white, black and grays carried a spurious hue. CSS Color 4 treats a
  # chroma at or below 4e-6 as achromatic (a powerless hue), so mixing
  # white with blue in Oklch swung through that spurious hue.
  #
  # CSS Color 4 fixed the same problem by recomputing the matrices at
  # 64-bit precision against one consistent reference white (see
  # https://github.com/w3c/csswg-drafts/issues/6642 and the CSS Color 4
  # sample code, conversions.js). Its published XYZ -> LMS matrix is
  # tuned to the CSS D65 white (0.3127 / 0.3290, 1, 0.3583 / 0.3290),
  # not the library's, and would still leave white at a chroma of
  # 3.9e-5. So we follow the method rather than copy the numbers:
  #
  # * Oklab is defined by Ottosson from linear sRGB. His linear sRGB
  #   -> LMS matrix has rows that sum to exactly 1, so sRGB white maps
  #   to LMS (1, 1, 1) by construction.
  #
  # * M1 is that matrix times the library's own XYZ -> linear sRGB
  #   matrix, so the library's sRGB white maps to LMS (1, 1, 1) and
  #   on to Oklab (1, 0, 0).
  #
  # * M2 is the CSS Color 4 LMS' -> Oklab matrix, recalculated at 64-bit
  #   precision so that its a and b rows sum to zero.
  #
  # * Both inverses are computed from the forward matrices, so a round
  #   trip through Oklab is exact to double precision.
  #
  # Oklab values move by about 1e-5 against the old matrices (sRGB red
  # changes in the fifth decimal of a and b), well below anything
  # visible.

  # Ottosson's linear sRGB -> LMS matrix, as published.
  @linear_srgb_to_lms [
    [0.4122214708, 0.5363325363, 0.0514459929],
    [0.2119034982, 0.6806995451, 0.1073969566],
    [0.0883024619, 0.2817188376, 0.6299787005]
  ]

  {:ok, %{from_xyz: xyz_to_linear_srgb}} =
    Color.RGB.WorkingSpace.rgb_conversion_matrix(:SRGB)

  # XYZ (D65) -> LMS
  @m1 Lindbloom.matmul3(@linear_srgb_to_lms, xyz_to_linear_srgb)

  # LMS -> XYZ (D65)
  @m1_inv Lindbloom.invert3(@m1)

  # LMS' -> Oklab, from the CSS Color 4 sample code (conversions.js).
  @m2 [
    [0.2104542683093140, 0.7936177747023054, -0.0040720430116193],
    [1.9779985324311684, -2.4285922420485799, 0.4505937096174110],
    [0.0259040424655478, 0.7827717124575296, -0.8086757549230774]
  ]

  # Oklab -> LMS'
  @m2_inv Lindbloom.invert3(@m2)

  @doc """
  Converts a CIE `XYZ` triple (D65, `Y ∈ [0, 1]`) to an Oklab `{L, a, b}`.

  ### Arguments

  * `xyz` is an `{X, Y, Z}` tuple relative to the D65 reference white.

  ### Returns

  * An `{l, a, b}` tuple where `L` is perceptual lightness (0 for black,
    1 for the reference white) and `a`/`b` are green-red / blue-yellow
    opponent axes.

  ### Example

      iex> {l, a, b} = Color.Conversion.Oklab.xyz_to_oklab({0.95047, 1.0, 1.08883})
      iex> {Float.round(l, 9), abs(a) < 1.0e-9, abs(b) < 1.0e-9}
      {1.0, true, true}

  """
  @spec xyz_to_oklab(Color.Conversion.Lindbloom.triple()) :: Color.Conversion.Lindbloom.triple()
  def xyz_to_oklab({_x, _y, _z} = xyz) do
    lms = Lindbloom.rgb_to_xyz(xyz, @m1)
    lms_p = cbrt_triple(lms)
    Lindbloom.rgb_to_xyz(lms_p, @m2)
  end

  @doc """
  Converts an Oklab `{L, a, b}` triple to CIE `XYZ` (D65, `Y ∈ [0, 1]`).

  ### Arguments

  * `oklab` is an `{L, a, b}` tuple.

  ### Returns

  * An `{X, Y, Z}` tuple.

  ### Example

      iex> {x, y, z} = Color.Conversion.Oklab.oklab_to_xyz({1.0, 0.0, 0.0})
      iex> {Float.round(x, 4), Float.round(y, 4), Float.round(z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec oklab_to_xyz(Color.Conversion.Lindbloom.triple()) :: Color.Conversion.Lindbloom.triple()
  def oklab_to_xyz({_l, _a, _b} = oklab) do
    lms_p = Lindbloom.rgb_to_xyz(oklab, @m2_inv)
    lms = cube_triple(lms_p)
    Lindbloom.rgb_to_xyz(lms, @m1_inv)
  end

  @doc """
  Converts Oklab `{L, a, b}` to cylindrical Oklch `{L, C, h}`.

  The hue `h` is returned in degrees in the range `[0, 360)`.

  ### Arguments

  * `oklab` is an `{L, a, b}` tuple.

  ### Returns

  * An `{L, C, h}` tuple.

  ### Example

      iex> Color.Conversion.Oklab.oklab_to_oklch({0.5, 0.0, 0.0})
      {0.5, 0.0, 0.0}

  """
  @spec oklab_to_oklch(Color.Conversion.Lindbloom.triple()) :: Color.Conversion.Lindbloom.triple()
  def oklab_to_oklch({l, a, b}) do
    c = :math.sqrt(a * a + b * b)

    h =
      case :math.atan2(b, a) * 180 / :math.pi() do
        deg when deg < 0 -> deg + 360
        deg -> deg
      end

    {l, c, h}
  end

  @doc """
  Converts cylindrical Oklch `{L, C, h}` to Oklab `{L, a, b}`.

  ### Arguments

  * `oklch` is an `{L, C, h}` tuple where `h` is in degrees.

  ### Returns

  * An `{L, a, b}` tuple.

  ### Example

      iex> Color.Conversion.Oklab.oklch_to_oklab({0.5, 0.0, 0.0})
      {0.5, 0.0, 0.0}

  """
  @spec oklch_to_oklab(Color.Conversion.Lindbloom.triple()) :: Color.Conversion.Lindbloom.triple()
  def oklch_to_oklab({l, c, h}) do
    rad = h * :math.pi() / 180
    {l, c * :math.cos(rad), c * :math.sin(rad)}
  end

  defp cbrt_triple({a, b, c}) do
    {cbrt(a), cbrt(b), cbrt(c)}
  end

  defp cube_triple({a, b, c}) do
    {a * a * a, b * b * b, c * c * c}
  end

  defp cbrt(x) when x >= 0 do
    :math.pow(x, 1 / 3)
  end

  defp cbrt(x) do
    -:math.pow(-x, 1 / 3)
  end
end
