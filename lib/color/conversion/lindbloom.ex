defmodule Color.Conversion.Lindbloom do
  @moduledoc """
  Color space conversion functions based on the formulas published by
  Bruce Lindbloom at http://www.brucelindbloom.com/index.html?Math.html.

  All functions operate on plain tuples/lists of floats so they can be
  composed freely. Reference whites (`wr`) are supplied as `{xr, yr, zr}`
  tuples in the same scale as the `XYZ` values (typically `Y = 1.0` or
  `Y = 100.0`; both work as long as the inputs are consistent).

  The CIE constants `ε` and `κ` are used in their exact rational form as
  recommended by Lindbloom, rather than the rounded values found in many
  older references.

  ### Constants

  * `ε = 216/24_389 ≈ 0.008856`.

  * `κ = 24_389/27 ≈ 903.2963`.

  """

  @typedoc "Three channel values, such as `{x, y, z}` or `{r, g, b}`."
  @type triple :: {number(), number(), number()}

  @typedoc "A 3×3 matrix as a list of three three-element rows."
  @type matrix :: [[number()]]

  # CIE standard (exact rational form, per Lindbloom)
  @epsilon 216 / 24_389
  @kappa 24_389 / 27

  # Rec. 2020 transfer constants (BT.2020, 12-bit precision)
  @alpha_2020 1.09929682680944
  @beta_2020 0.018053968510807

  # PQ constants (from SMPTE ST 2084 / Rec. ITU-R BT.2100)
  @pq_m1 0.1593017578125
  @pq_m2 78.84375
  @pq_c1 0.8359375
  @pq_c2 18.8515625
  @pq_c3 18.6875

  # HLG constants (from ARIB STD-B67 / ITU-R BT.2100)
  @hlg_a 0.17883277
  @hlg_b 0.28466892
  @hlg_c 0.55991073

  @doc """
  Returns the CIE constants `ε` and `κ` used by the conversions.

  ### Returns

  * A `{epsilon, kappa}` tuple of floats.

  ### Example

      iex> {e, k} = Color.Conversion.Lindbloom.constants()
      iex> Float.round(e, 6)
      0.008856
      iex> Float.round(k, 4)
      903.2963

  """
  @spec constants() :: {float(), float()}
  def constants do
    {@epsilon, @kappa}
  end

  # ---------------------------------------------------------------------------
  # XYZ <-> xyY
  # ---------------------------------------------------------------------------

  @doc """
  Converts a CIE `XYZ` triple to `xyY`.

  When `X + Y + Z = 0` the chromaticity is taken from the reference white
  as prescribed by Lindbloom.

  ### Arguments

  * `xyz` is an `{x, y, z}` tuple.

  * `wr` is the `{xr, yr, zr}` reference white used when `X + Y + Z = 0`.

  ### Returns

  * An `{x, y, y_big}` tuple where `x` and `y` are chromaticity coordinates
    and `y_big` is the original `Y`.

  ### Examples

      iex> Color.Conversion.Lindbloom.xyz_to_xyy({0.5, 0.5, 0.5}, {0.95047, 1.0, 1.08883})
      {0.3333333333333333, 0.3333333333333333, 0.5}

      iex> {x, y, yy} = Color.Conversion.Lindbloom.xyz_to_xyy({0.95047, 1.0, 1.08883}, {0.95047, 1.0, 1.08883})
      iex> {Float.round(x, 5), Float.round(y, 5), Float.round(yy, 4)}
      {0.31273, 0.32902, 1.0}

  """
  @spec xyz_to_xyy(triple(), triple()) :: triple()
  def xyz_to_xyy({x, y, z}, {xr, yr, zr}) do
    sum = x + y + z

    if sum == 0 do
      denom = xr + yr + zr
      {xr / denom, yr / denom, 0.0}
    else
      {x / sum, y / sum, y}
    end
  end

  @doc """
  Converts `xyY` chromaticity coordinates to a CIE `XYZ` triple.

  ### Arguments

  * `xyy` is an `{x, y, y_big}` tuple.

  ### Returns

  * An `{X, Y, Z}` tuple.

  ### Example

      iex> {x, y, z} = Color.Conversion.Lindbloom.xyy_to_xyz({0.3127, 0.3290, 1.0})
      iex> {Float.round(x, 5), Float.round(y, 5), Float.round(z, 5)}
      {0.95046, 1.0, 1.08906}

  """
  @spec xyy_to_xyz(triple()) :: triple()
  def xyy_to_xyz({x, y, yy}) do
    if y == 0 do
      {0.0, 0.0, 0.0}
    else
      {x * yy / y, yy, (1.0 - x - y) * yy / y}
    end
  end

  # ---------------------------------------------------------------------------
  # XYZ <-> Lab
  # ---------------------------------------------------------------------------

  @doc """
  Converts a CIE `XYZ` triple to CIE `L*a*b*`.

  ### Arguments

  * `xyz` is an `{X, Y, Z}` tuple.

  * `wr` is the `{Xr, Yr, Zr}` reference white tuple.

  ### Returns

  * An `{l, a, b}` tuple.

  ### Example

      iex> Color.Conversion.Lindbloom.xyz_to_lab({0.95047, 1.0, 1.08883}, {0.95047, 1.0, 1.08883})
      {100.0, 0.0, 0.0}

  """
  @spec xyz_to_lab(triple(), triple()) :: triple()
  def xyz_to_lab({x, y, z}, {xr, yr, zr}) do
    fx = lab_f(x / xr)
    fy = lab_f(y / yr)
    fz = lab_f(z / zr)

    {116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)}
  end

  @doc """
  Converts CIE `L*a*b*` to a CIE `XYZ` triple.

  ### Arguments

  * `lab` is an `{l, a, b}` tuple.

  * `wr` is the `{Xr, Yr, Zr}` reference white tuple.

  ### Returns

  * An `{X, Y, Z}` tuple.

  ### Example

      iex> {x, y, z} = Color.Conversion.Lindbloom.lab_to_xyz({100.0, 0.0, 0.0}, {0.95047, 1.0, 1.08883})
      iex> {Float.round(x, 5), Float.round(y, 5), Float.round(z, 5)}
      {0.95047, 1.0, 1.08883}

  """
  @spec lab_to_xyz(triple(), triple()) :: triple()
  def lab_to_xyz({l, a, b}, {xr, yr, zr}) do
    fy = (l + 16) / 116
    fx = a / 500 + fy
    fz = fy - b / 200

    xr_rel = lab_f_inv(fx)

    yr_rel =
      if l > @kappa * @epsilon do
        fy * fy * fy
      else
        l / @kappa
      end

    zr_rel = lab_f_inv(fz)

    {xr_rel * xr, yr_rel * yr, zr_rel * zr}
  end

  defp lab_f(t) when t > @epsilon do
    :math.pow(t, 1 / 3)
  end

  defp lab_f(t) do
    (@kappa * t + 16) / 116
  end

  defp lab_f_inv(f) do
    f3 = f * f * f

    if f3 > @epsilon do
      f3
    else
      (116 * f - 16) / @kappa
    end
  end

  # ---------------------------------------------------------------------------
  # XYZ <-> Luv
  # ---------------------------------------------------------------------------

  @doc """
  Converts a CIE `XYZ` triple to CIE `L*u*v*`.

  ### Arguments

  * `xyz` is an `{X, Y, Z}` tuple.

  * `wr` is the `{Xr, Yr, Zr}` reference white tuple.

  ### Returns

  * An `{l, u, v}` tuple.

  ### Example

      iex> Color.Conversion.Lindbloom.xyz_to_luv({0.0, 0.0, 0.0}, {0.95047, 1.0, 1.08883})
      {0.0, 0.0, 0.0}

  """
  @spec xyz_to_luv(triple(), triple()) :: triple()
  def xyz_to_luv({x, y, z}, {xr, yr, zr}) when x == 0 and y == 0 and z == 0 do
    _ = {xr, yr, zr}
    {0.0, 0.0, 0.0}
  end

  def xyz_to_luv({x, y, z}, {xr, yr, zr}) do
    {up, vp} = uv_prime(x, y, z)
    {urp, vrp} = uv_prime(xr, yr, zr)

    yrel = y / yr

    l =
      if yrel > @epsilon do
        116 * :math.pow(yrel, 1 / 3) - 16
      else
        @kappa * yrel
      end

    {l, 13 * l * (up - urp), 13 * l * (vp - vrp)}
  end

  @doc """
  Converts CIE `L*u*v*` to a CIE `XYZ` triple.

  ### Arguments

  * `luv` is an `{l, u, v}` tuple.

  * `wr` is the `{Xr, Yr, Zr}` reference white tuple.

  ### Returns

  * An `{X, Y, Z}` tuple.

  ### Example

      iex> Color.Conversion.Lindbloom.luv_to_xyz({0.0, 0.0, 0.0}, {0.95047, 1.0, 1.08883})
      {0.0, 0.0, 0.0}

  """
  @spec luv_to_xyz(triple(), triple()) :: triple()
  def luv_to_xyz({l, _u, _v}, _wr) when l == 0 do
    {0.0, 0.0, 0.0}
  end

  def luv_to_xyz({l, u, v}, {xr, yr, zr}) do
    y =
      if l > @kappa * @epsilon do
        fy = (l + 16) / 116
        fy * fy * fy * yr
      else
        l / @kappa * yr
      end

    {u0, v0} = uv_prime(xr, yr, zr)

    # X = 9 Y u' / (4 v') and Z = Y (12 - 3 u' - 20 v') / (4 v'), with
    # u' and v' scaled by 13 L so that the only divisor is 13 L v'.
    scaled_u = u + 13 * l * u0
    scaled_v = v + 13 * l * v0

    x = 9 * y * scaled_u / (4 * scaled_v)
    z = y * (156 * l - 3 * scaled_u - 20 * scaled_v) / (4 * scaled_v)

    {x, y, z}
  end

  # Whether `luv_to_xyz/2` can convert a color: a nonzero lightness with
  # a v' of zero has no XYZ.
  @doc false
  @spec luv_decodable?(triple(), triple()) :: boolean()
  def luv_decodable?({l, _u, v}, {xr, yr, zr}) do
    {_u0, v0} = uv_prime(xr, yr, zr)
    l == 0 or v + 13 * l * v0 != 0
  end

  defp uv_prime(x, y, z) do
    denom = x + 15 * y + 3 * z

    if denom == 0 do
      {0.0, 0.0}
    else
      {4 * x / denom, 9 * y / denom}
    end
  end

  # ---------------------------------------------------------------------------
  # Lab <-> LCHab  and  Luv <-> LCHuv
  # ---------------------------------------------------------------------------

  @doc """
  Converts CIE `L*a*b*` to cylindrical `LCHab`.

  ### Arguments

  * `lab` is an `{l, a, b}` tuple.

  ### Returns

  * An `{l, c, h}` tuple where `h` is in degrees in the range `[0, 360)`.

  ### Example

      iex> Color.Conversion.Lindbloom.lab_to_lchab({50.0, 0.0, 0.0})
      {50.0, 0.0, 0.0}

  """
  @spec lab_to_lchab(triple()) :: triple()
  def lab_to_lchab({l, a, b}) do
    {l, :math.sqrt(a * a + b * b), degrees_atan2(b, a)}
  end

  @doc """
  Converts cylindrical `LCHab` to CIE `L*a*b*`.

  ### Arguments

  * `lch` is an `{l, c, h}` tuple with `h` in degrees.

  ### Returns

  * An `{l, a, b}` tuple.

  ### Example

      iex> Color.Conversion.Lindbloom.lchab_to_lab({50.0, 0.0, 0.0})
      {50.0, 0.0, 0.0}

  """
  @spec lchab_to_lab(triple()) :: triple()
  def lchab_to_lab({l, c, h}) do
    rad = h * :math.pi() / 180
    {l, c * :math.cos(rad), c * :math.sin(rad)}
  end

  @doc """
  Converts CIE `L*u*v*` to cylindrical `LCHuv`.

  ### Arguments

  * `luv` is an `{l, u, v}` tuple.

  ### Returns

  * An `{l, c, h}` tuple where `h` is in degrees in the range `[0, 360)`.

  ### Example

      iex> Color.Conversion.Lindbloom.luv_to_lchuv({50.0, 0.0, 0.0})
      {50.0, 0.0, 0.0}

  """
  @spec luv_to_lchuv(triple()) :: triple()
  def luv_to_lchuv({l, u, v}) do
    {l, :math.sqrt(u * u + v * v), degrees_atan2(v, u)}
  end

  @doc """
  Converts cylindrical `LCHuv` to CIE `L*u*v*`.

  ### Arguments

  * `lch` is an `{l, c, h}` tuple with `h` in degrees.

  ### Returns

  * An `{l, u, v}` tuple.

  ### Example

      iex> Color.Conversion.Lindbloom.lchuv_to_luv({50.0, 0.0, 0.0})
      {50.0, 0.0, 0.0}

  """
  @spec lchuv_to_luv(triple()) :: triple()
  def lchuv_to_luv({l, c, h}) do
    rad = h * :math.pi() / 180
    {l, c * :math.cos(rad), c * :math.sin(rad)}
  end

  defp degrees_atan2(y, x) do
    case :math.atan2(y, x) * 180 / :math.pi() do
      h when h < 0 -> h + 360
      h -> h
    end
  end

  # ---------------------------------------------------------------------------
  # RGB <-> XYZ  (linear RGB, given a 3x3 working-space matrix)
  # ---------------------------------------------------------------------------

  @doc """
  Converts linear `RGB` to `XYZ` using a working-space matrix `m`.

  Uses plain f64 arithmetic rather than `Nx`: for single-color 3x3 work
  the BEAM's float ops are roughly 25x faster than `Nx` on the host
  backend, and preserve double precision. `Nx` is still the right choice
  for batched color operations elsewhere in this project.

  ### Arguments

  * `rgb` is an `{r, g, b}` tuple of linear (companding-removed) values.

  * `m` is the 3x3 RGB→XYZ matrix for the working space, as a list of
    three three-element rows.

  ### Returns

  * An `{X, Y, Z}` tuple.

  ### Example

      iex> m = [[0.4124564, 0.3575761, 0.1804375],
      ...>      [0.2126729, 0.7151522, 0.0721750],
      ...>      [0.0193339, 0.1191920, 0.9503041]]
      iex> {x, y, z} = Color.Conversion.Lindbloom.rgb_to_xyz({1.0, 1.0, 1.0}, m)
      iex> {Float.round(x, 4), Float.round(y, 4), Float.round(z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec rgb_to_xyz(triple(), matrix()) :: triple()
  def rgb_to_xyz({r, g, b}, [[m11, m12, m13], [m21, m22, m23], [m31, m32, m33]]) do
    {
      m11 * r + m12 * g + m13 * b,
      m21 * r + m22 * g + m23 * b,
      m31 * r + m32 * g + m33 * b
    }
  end

  @doc """
  Converts `XYZ` to linear `RGB` using the inverse working-space matrix `mi`.

  ### Arguments

  * `xyz` is an `{X, Y, Z}` tuple.

  * `mi` is the 3x3 XYZ→RGB (inverse) matrix, as a list of three
    three-element rows.

  ### Returns

  * An `{r, g, b}` tuple of linear values.

  ### Example

      iex> primaries = {{0.64, 0.33}, {0.30, 0.60}, {0.15, 0.06}}
      iex> white = {0.95047, 1.0, 1.08883}
      iex> to_rgb = primaries |> Color.Conversion.Lindbloom.working_space_matrix(white) |> Color.Conversion.Lindbloom.invert3()
      iex> {r, g, b} = Color.Conversion.Lindbloom.xyz_to_rgb(white, to_rgb)
      iex> {Float.round(r, 6), Float.round(g, 6), Float.round(b, 6)}
      {1.0, 1.0, 1.0}

  """
  @spec xyz_to_rgb(triple(), matrix()) :: triple()
  def xyz_to_rgb({x, y, z}, [[m11, m12, m13], [m21, m22, m23], [m31, m32, m33]]) do
    {
      m11 * x + m12 * y + m13 * z,
      m21 * x + m22 * y + m23 * z,
      m31 * x + m32 * y + m33 * z
    }
  end

  @doc """
  Computes the 3x3 RGB→XYZ matrix for an RGB working space from its
  primary chromaticities and reference white, per Lindbloom.

  Given the primaries `{xr, yr}`, `{xg, yg}`, `{xb, yb}` and the reference
  white `{Xw, Yw, Zw}` the matrix is `[Sr·Xr Sg·Xg Sb·Xb; …]` where the
  scale factors `S` are found by solving `M · [Sr Sg Sb]ᵀ = W`.

  ### Arguments

  * `primaries` is a `{{xr, yr}, {xg, yg}, {xb, yb}}` tuple of chromaticities.

  * `wr` is the `{Xw, Yw, Zw}` reference white.

  ### Returns

  * The RGB→XYZ matrix as a list of three three-element rows.

  ### Example

      iex> primaries = {{0.64, 0.33}, {0.30, 0.60}, {0.15, 0.06}}
      iex> [first_row | _] = Color.Conversion.Lindbloom.working_space_matrix(primaries, {0.95047, 1.0, 1.08883})
      iex> Enum.map(first_row, &Float.round(&1, 4))
      [0.4125, 0.3576, 0.1804]

  """
  @spec working_space_matrix(
          {{number(), number()}, {number(), number()}, {number(), number()}},
          triple()
        ) :: matrix()
  def working_space_matrix({{xr_p, yr_p}, {xg_p, yg_p}, {xb_p, yb_p}}, {xw, yw, zw}) do
    xr = xr_p / yr_p
    zr = (1 - xr_p - yr_p) / yr_p

    xg = xg_p / yg_p
    zg = (1 - xg_p - yg_p) / yg_p

    xb = xb_p / yb_p
    zb = (1 - xb_p - yb_p) / yb_p

    # Solve [xr xg xb; 1 1 1; zr zg zb] * [Sr Sg Sb]ᵀ = [Xw Yw Zw]ᵀ
    {sr, sg, sb} =
      solve3(
        [[xr, xg, xb], [1.0, 1.0, 1.0], [zr, zg, zb]],
        {xw, yw, zw}
      )

    [
      [sr * xr, sg * xg, sb * xb],
      [sr, sg, sb],
      [sr * zr, sg * zg, sb * zb]
    ]
  end

  # Cramer's rule for a 3x3 system (Mx = v).
  defp solve3([[a, b, c], [d, e, f], [g, h, i]], {u, v, w}) do
    det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)

    x = (u * (e * i - f * h) - b * (v * i - f * w) + c * (v * h - e * w)) / det
    y = (a * (v * i - f * w) - u * (d * i - f * g) + c * (d * w - v * g)) / det
    z = (a * (e * w - v * h) - b * (d * w - v * g) + u * (d * h - e * g)) / det

    {x, y, z}
  end

  @doc """
  Multiplies two 3x3 matrices given as lists of rows.

  ### Arguments

  * `a` is a 3x3 matrix as a list of three three-element rows.

  * `b` is a 3x3 matrix in the same shape.

  ### Returns

  * The product `a · b` in the same shape.

  ### Example

      iex> Color.Conversion.Lindbloom.matmul3([[1, 2, 0], [0, 1, 0], [0, 0, 1]], [[1, 0, 0], [3, 1, 0], [0, 0, 2]])
      [[7, 2, 0], [3, 1, 0], [0, 0, 2]]

  """
  @spec matmul3(matrix(), matrix()) :: matrix()
  def matmul3(
        [[a11, a12, a13], [a21, a22, a23], [a31, a32, a33]],
        [[b11, b12, b13], [b21, b22, b23], [b31, b32, b33]]
      ) do
    [
      [
        a11 * b11 + a12 * b21 + a13 * b31,
        a11 * b12 + a12 * b22 + a13 * b32,
        a11 * b13 + a12 * b23 + a13 * b33
      ],
      [
        a21 * b11 + a22 * b21 + a23 * b31,
        a21 * b12 + a22 * b22 + a23 * b32,
        a21 * b13 + a22 * b23 + a23 * b33
      ],
      [
        a31 * b11 + a32 * b21 + a33 * b31,
        a31 * b12 + a32 * b22 + a33 * b32,
        a31 * b13 + a32 * b23 + a33 * b33
      ]
    ]
  end

  @doc """
  Inverts a 3x3 matrix represented as a list of rows. Used to derive the
  XYZ→RGB matrix from the RGB→XYZ matrix.

  ### Arguments

  * `m` is a 3x3 matrix as a list of three three-element rows.

  ### Returns

  * The inverse matrix in the same shape.

  ### Example

      iex> Color.Conversion.Lindbloom.invert3([[2.0, 0.0, 0.0], [0.0, 4.0, 0.0], [0.0, 0.0, 0.5]])
      [[0.5, 0.0, 0.0], [0.0, 0.25, 0.0], [0.0, 0.0, 2.0]]

  """
  @spec invert3(matrix()) :: matrix()
  def invert3([[a, b, c], [d, e, f], [g, h, i]]) do
    det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)

    [
      [(e * i - f * h) / det, (c * h - b * i) / det, (b * f - c * e) / det],
      [(f * g - d * i) / det, (a * i - c * g) / det, (c * d - a * f) / det],
      [(d * h - e * g) / det, (b * g - a * h) / det, (a * e - b * d) / det]
    ]
  end

  # ---------------------------------------------------------------------------
  # Companding (gamma / sRGB / L*)
  #
  # Every curve but PQ is extended to negative values by mirroring it,
  # as CSS Color 4 and IEC 61966-2-4 (xvYCC) do, so the channels of an
  # out-of-gamut color keep a magnitude that can be mixed with others.
  # ---------------------------------------------------------------------------

  @doc """
  Applies simple gamma companding (linear → non-linear).

  ### Arguments

  * `v` is a linear channel value.

  * `gamma` is the gamma exponent (for example `2.2`).

  ### Returns

  * The companded value as a float, with the sign of `v` kept for
    negative input.

  ### Example

      iex> Color.Conversion.Lindbloom.gamma_compand(0.5, 2.2) |> Float.round(6)
      0.72974

  """
  @spec gamma_compand(number(), number()) :: float()
  def gamma_compand(v, gamma) do
    cond do
      v == 0 -> 0.0
      v > 0 -> :math.pow(v, 1 / gamma)
      true -> -:math.pow(-v, 1 / gamma)
    end
  end

  @doc """
  Inverts simple gamma companding (non-linear → linear).

  ### Arguments

  * `v` is a companded channel value.

  * `gamma` is the gamma exponent.

  ### Returns

  * The linear value as a float, with the sign of `v` kept for negative
    input.

  ### Example

      iex> Color.Conversion.Lindbloom.gamma_inverse_compand(0.72974, 2.2) |> Float.round(6)
      0.5

  """
  @spec gamma_inverse_compand(number(), number()) :: float()
  def gamma_inverse_compand(v, gamma) do
    cond do
      v == 0 -> 0.0
      v > 0 -> :math.pow(v, gamma)
      true -> -:math.pow(-v, gamma)
    end
  end

  @doc """
  Applies the sRGB companding function (linear → sRGB).

  ### Arguments

  * `v` is a linear channel value in `[0, 1]`.

  ### Returns

  * The sRGB-encoded value as a float, with the sign of `v` kept for
    negative input.

  ### Example

      iex> Color.Conversion.Lindbloom.srgb_compand(0.5) |> Float.round(6)
      0.735357

  """
  @spec srgb_compand(number()) :: float()
  def srgb_compand(v) when v < 0 do
    -srgb_compand(-v)
  end

  def srgb_compand(v) when v <= 0.0031308 do
    12.92 * v
  end

  def srgb_compand(v) do
    1.055 * :math.pow(v, 1 / 2.4) - 0.055
  end

  @doc """
  Inverts the sRGB companding function (sRGB → linear).

  ### Arguments

  * `v` is a companded sRGB channel value in `[0, 1]`.

  ### Returns

  * The linear value as a float, with the sign of `v` kept for negative
    input.

  ### Example

      iex> Color.Conversion.Lindbloom.srgb_inverse_compand(0.735357) |> Float.round(6)
      0.5

  """
  @spec srgb_inverse_compand(number()) :: float()
  def srgb_inverse_compand(v) when v < 0 do
    -srgb_inverse_compand(-v)
  end

  def srgb_inverse_compand(v) when v <= 0.04045 do
    v / 12.92
  end

  def srgb_inverse_compand(v) do
    :math.pow((v + 0.055) / 1.055, 2.4)
  end

  @doc """
  Applies the L* companding function (linear → L*).

  ### Arguments

  * `v` is a linear channel value in `[0, 1]`.

  ### Returns

  * The L*-encoded value as a float, with the sign of `v` kept for
    negative input.

  ### Example

      iex> Color.Conversion.Lindbloom.l_star_compand(0.5) |> Float.round(6)
      0.760693

  """
  @spec l_star_compand(number()) :: float()
  def l_star_compand(v) when v < 0 do
    -l_star_compand(-v)
  end

  def l_star_compand(v) when v <= @epsilon do
    v * @kappa / 100
  end

  def l_star_compand(v) do
    1.16 * :math.pow(v, 1 / 3) - 0.16
  end

  @doc """
  Inverts the L* companding function (L* → linear).

  ### Arguments

  * `v` is an L*-companded channel value.

  ### Returns

  * The linear value as a float, with the sign of `v` kept for negative
    input.

  ### Example

      iex> Color.Conversion.Lindbloom.l_star_inverse_compand(0.760693) |> Float.round(4)
      0.5

  """
  @spec l_star_inverse_compand(number()) :: float()
  def l_star_inverse_compand(v) when v < 0 do
    -l_star_inverse_compand(-v)
  end

  def l_star_inverse_compand(v) when v <= 0.08 do
    100 * v / @kappa
  end

  def l_star_inverse_compand(v) do
    t = (v + 0.16) / 1.16
    t * t * t
  end

  # ---------------------------------------------------------------------------
  # Rec. 709 / Rec. 2020 (SDR video) transfer functions
  # ---------------------------------------------------------------------------

  @doc """
  Applies the ITU-R BT.709 opto-electronic transfer function
  (linear → non-linear).

  BT.709 uses the same shape as the Rec. 2020 SDR curve but is defined
  at 8/10-bit precision; this implementation matches both.

  ### Arguments

  * `v` is a linear channel value in `[0, 1]`.

  ### Returns

  * The Rec. 709-encoded value as a float, with the sign of `v` kept for
    negative input.

  ### Example

      iex> Color.Conversion.Lindbloom.rec709_compand(0.5) |> Float.round(6)
      0.705515

  """
  @spec rec709_compand(number()) :: float()
  def rec709_compand(v) when v < 0 do
    -rec709_compand(-v)
  end

  def rec709_compand(v) when v < 0.018 do
    4.5 * v
  end

  def rec709_compand(v) do
    1.099 * :math.pow(v, 0.45) - 0.099
  end

  @doc """
  Inverts the BT.709 OETF (non-linear → linear).

  ### Arguments

  * `v` is a non-linear BT.709 channel value in `[0, 1]`.

  ### Returns

  * The linear value as a float, with the sign of `v` kept for negative
    input.

  ### Example

      iex> Color.Conversion.Lindbloom.rec709_inverse_compand(0.705515) |> Float.round(6)
      0.5

  """
  @spec rec709_inverse_compand(number()) :: float()
  def rec709_inverse_compand(v) when v < 0 do
    -rec709_inverse_compand(-v)
  end

  def rec709_inverse_compand(v) when v < 0.081 do
    v / 4.5
  end

  def rec709_inverse_compand(v) do
    :math.pow((v + 0.099) / 1.099, 1 / 0.45)
  end

  @doc """
  Applies the ITU-R BT.2020 OETF at 12-bit precision
  (linear → non-linear).

  BT.2020 refines the BT.709 curve with higher-precision constants for
  12-bit systems. At 10-bit precision BT.2020 is identical to BT.709.

  ### Arguments

  * `v` is a linear channel value in `[0, 1]`.

  ### Returns

  * The Rec. 2020-encoded value as a float, with the sign of `v` kept
    for negative input.

  ### Example

      iex> Color.Conversion.Lindbloom.rec2020_compand(0.5) |> Float.round(6)
      0.705436

  """
  @spec rec2020_compand(number()) :: float()
  def rec2020_compand(v) when v < 0 do
    -rec2020_compand(-v)
  end

  def rec2020_compand(v) when v < @beta_2020 do
    4.5 * v
  end

  def rec2020_compand(v) do
    @alpha_2020 * :math.pow(v, 0.45) - (@alpha_2020 - 1)
  end

  @doc """
  Inverts the BT.2020 12-bit OETF (non-linear → linear).

  ### Arguments

  * `v` is a non-linear BT.2020 channel value in `[0, 1]`.

  ### Returns

  * The linear value as a float, with the sign of `v` kept for negative
    input.

  ### Example

      iex> Color.Conversion.Lindbloom.rec2020_inverse_compand(0.705436) |> Float.round(4)
      0.5

  """
  @spec rec2020_inverse_compand(number()) :: float()
  def rec2020_inverse_compand(v) when v < 0 do
    -rec2020_inverse_compand(-v)
  end

  def rec2020_inverse_compand(v) when v < 4.5 * @beta_2020 do
    v / 4.5
  end

  def rec2020_inverse_compand(v) do
    :math.pow((v + (@alpha_2020 - 1)) / @alpha_2020, 1 / 0.45)
  end

  # ---------------------------------------------------------------------------
  # Rec. 2100 HDR: PQ (SMPTE ST 2084) and HLG (Hybrid Log-Gamma)
  # ---------------------------------------------------------------------------

  @doc """
  Applies the SMPTE ST 2084 / BT.2100 PQ inverse EOTF
  (linear luminance → non-linear PQ signal).

  Input is absolute luminance in `[0, 1]` where `1.0` represents
  10,000 cd/m². Output is the PQ-encoded signal in `[0, 1]`.

  ### Arguments

  * `v` is a linear luminance value in `[0, 1]`.

  ### Returns

  * The PQ-encoded signal as a float in `[0, 1]`.

  ### Example

      iex> Color.Conversion.Lindbloom.pq_compand(0.5) |> Float.round(6)
      0.926547

  """
  @spec pq_compand(number()) :: float()
  def pq_compand(v) when v <= 0 do
    0.0
  end

  def pq_compand(v) do
    y = :math.pow(v, @pq_m1)
    :math.pow((@pq_c1 + @pq_c2 * y) / (1 + @pq_c3 * y), @pq_m2)
  end

  # Whether `pq_inverse_compand/1` can decode a signal. Above the PQ
  # peak (a signal of about 1.98) its denominator reaches zero, and the
  # power of a negative base raises; the signal must also stay far
  # enough below that peak that the result does not overflow.
  @doc false
  @spec pq_decodable?(number()) :: boolean()
  def pq_decodable?(v) when v <= 0 do
    true
  end

  def pq_decodable?(v) do
    ep = :math.pow(v, 1 / @pq_m2)
    den = @pq_c2 - @pq_c3 * ep
    den > 0 and den * 1.0e10 > ep - @pq_c1
  end

  # Whether `hlg_inverse_compand/1` can decode a signal without its
  # exponential overflowing.
  @doc false
  @spec hlg_decodable?(number()) :: boolean()
  def hlg_decodable?(v) do
    (abs(v) - @hlg_c) / @hlg_a <= 600
  end

  @doc """
  Applies the SMPTE ST 2084 / BT.2100 PQ EOTF
  (PQ signal → linear luminance in `[0, 1]` where `1.0` = 10,000 cd/m²).

  ### Arguments

  * `v` is a PQ-encoded value in `[0, 1]`.

  ### Returns

  * The linear luminance as a float in `[0, 1]`, where `1.0` is 10,000
    cd/m².

  ### Example

      iex> Color.Conversion.Lindbloom.pq_inverse_compand(0.926547) |> Float.round(4)
      0.5

  """
  @spec pq_inverse_compand(number()) :: float()
  def pq_inverse_compand(v) when v <= 0 do
    0.0
  end

  def pq_inverse_compand(v) do
    ep = :math.pow(v, 1 / @pq_m2)
    num = max(ep - @pq_c1, 0)
    den = @pq_c2 - @pq_c3 * ep
    :math.pow(num / den, 1 / @pq_m1)
  end

  @doc """
  Applies the Hybrid Log-Gamma inverse EOTF
  (linear scene-referred light → HLG signal).

  Input and output are both in `[0, 1]`. The HLG curve is gamma at the
  dark end and logarithmic at the bright end, meeting at `E = 1/12`.

  ### Arguments

  * `v` is a linear channel value in `[0, 1]`.

  ### Returns

  * The HLG-encoded signal as a float, with the sign of `v` kept for
    negative input.

  ### Example

      iex> Color.Conversion.Lindbloom.hlg_compand(0.5) |> Float.round(6)
      0.871643

  """
  @spec hlg_compand(number()) :: float()
  def hlg_compand(v) when v < 0 do
    -hlg_compand(-v)
  end

  def hlg_compand(v) when v <= 1 / 12 do
    :math.sqrt(3 * v)
  end

  def hlg_compand(v) do
    @hlg_a * :math.log(12 * v - @hlg_b) + @hlg_c
  end

  @doc """
  Applies the HLG EOTF (HLG signal → linear scene-referred light).

  ### Arguments

  * `v` is an HLG-encoded channel value in `[0, 1]`.

  ### Returns

  * The linear value as a float, with the sign of `v` kept for negative
    input.

  ### Example

      iex> Color.Conversion.Lindbloom.hlg_inverse_compand(0.871643) |> Float.round(4)
      0.5

  """
  @spec hlg_inverse_compand(number()) :: float()
  def hlg_inverse_compand(v) when v < 0 do
    -hlg_inverse_compand(-v)
  end

  def hlg_inverse_compand(v) when v <= 0.5 do
    v * v / 3
  end

  def hlg_inverse_compand(v) do
    (:math.exp((v - @hlg_c) / @hlg_a) + @hlg_b) / 12
  end
end
