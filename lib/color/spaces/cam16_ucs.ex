defmodule Color.CAM16UCS do
  @moduledoc """
  CAM16-UCS perceptual color space.

  CAM16 is a full color appearance model (Li et al. 2017, an update of
  CIECAM02). CAM16-UCS is its uniform-color-space projection —
  a `(J', a', b')` triple where equal Euclidean distance corresponds
  to equal perceptual difference, even better than CIELAB.

  Conversions assume standard default viewing conditions:

  * Reference white: D65.

  * Adapting luminance `L_A = 64 / π / 5 ≈ 4.074` cd/m².

  * Background relative luminance `Y_b = 20`.

  * Average surround (`F = 1.0`, `c = 0.69`, `N_c = 1.0`).

  If you need non-default viewing conditions you can pass them as
  options to `from_xyz/2` and `to_xyz/2`, including the named `:dim`
  and `:dark` surrounds.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Lindbloom

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:j, :a, :b, :alpha]

  @typedoc """
  A `Color.CAM16UCS` colour. The CAM16-UCS uniform space coordinates:
  `j` is lightness in `[0, 100]`, `a` and `b` are red-green and
  yellow-blue chromatic coordinates.
  """
  @type t :: %__MODULE__{
          j: float() | nil,
          a: float() | nil,
          b: float() | nil,
          alpha: Color.Types.alpha()
        }

  # CAT16 cone matrix
  @mcat16 [
    [0.401288, 0.650173, -0.051461],
    [-0.250268, 1.204414, 0.045854],
    [-0.002079, 0.048952, 0.953127]
  ]

  @mcat16_inv Lindbloom.invert3(@mcat16)

  @default_xyz_w {95.047, 100.0, 108.883}
  @default_la 64 / :math.pi() / 5
  @default_yb 20.0
  @default_surround {1.0, 0.69, 1.0}

  # The largest exponent the inverse passes to `:math.exp/1`, well
  # below the ~709 at which a float overflows, so the products and
  # quotients that follow stay finite.
  @max_exponent 690

  # The CIE surrounds as {F, c, N_c} (CIE 159:2004, kept by CAM16).
  @surrounds %{
    average: {1.0, 0.69, 1.0},
    dim: {0.9, 0.59, 0.9},
    dark: {0.8, 0.525, 0.8}
  }

  @surround_names Map.keys(@surrounds)

  @option_keys [:xyz_w, :la, :yb, :surround]

  @doc """
  Converts CIE `XYZ` (D65, `Y ∈ [0, 1]`) to CAM16-UCS.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  * `options` is a keyword list.

  ### Options

  * `:xyz_w` is the adopted white as an `{x, y, z}` tuple scaled so
    `Y = 100`. Defaults to D65, `{95.047, 100.0, 108.883}`.

  * `:la` is the adapting field luminance in cd/m². Defaults to
    `64 / π / 5`, about `4.074`.

  * `:yb` is the relative background luminance. Defaults to `20.0`.

  * `:surround` is `:average`, `:dim`, `:dark` or an `{f, c, nc}`
    surround tuple. Defaults to `:average`, `{1.0, 0.69, 1.0}`; `:dim`
    is `{0.9, 0.59, 0.9}` and `:dark` is `{0.8, 0.525, 0.8}`.

  Every number in the viewing conditions must be positive.

  ### Returns

  * `{:ok, %Color.CAM16UCS{}}` where `j` is `J'`, `a` is `a'`, `b` is
    `b'`, or

  * `{:error, %Color.InvalidArgumentError{}}` for an unknown option or
    an option value that is not valid.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, ucs} = Color.CAM16UCS.from_xyz(%Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2})
      iex> {Float.round(ucs.j, 2), :math.sqrt(ucs.a * ucs.a + ucs.b * ucs.b) < 3.0}
      {100.0, true}

      iex> {:error, %Color.InvalidArgumentError{argument: :surround}} =
      ...>   Color.CAM16UCS.from_xyz(%Color.XYZ{x: 0.2, y: 0.3, z: 0.4}, surround: :dusk)

  """
  @spec from_xyz(Color.XYZ.t(), keyword()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(xyz, options \\ [])

  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz, options)
      when is_valid_xyz(xyz) do
    with {:ok, vc} <- viewing_conditions(options) do
      # Scale to 0..100 to match the standard CAM16 Y_w = 100
      {j, a, b} = xyz_to_cam16_ucs({x * 100, y * 100, z * 100}, vc)
      {:ok, %__MODULE__{j: j, a: a, b: b, alpha: alpha}}
    end
  end

  def from_xyz(other, _options) do
    Color.Validation.invalid_xyz(other)
  end

  @doc """
  Converts CAM16-UCS to CIE `XYZ` (D65, `Y ∈ [0, 1]`).

  ### Arguments

  * `ucs` is a `Color.CAM16UCS` struct.

  * `options` is a keyword list.

  ### Options

  * Takes the viewing-condition options of `from_xyz/2`; pass the
    same values that produced the color.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged D65/2°, or

  * `{:error, %Color.InvalidArgumentError{}}` for an unknown option or
    an option value that is not valid.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter, or

  * `{:error, %Color.InvalidColorError{}}` when its CAM16 inverse is
    unbounded: a colorfulness or lightness with no finite XYZ.

  ### Example

      iex> {:ok, xyz} = Color.CAM16UCS.to_xyz(%Color.CAM16UCS{j: 50.0, a: 0.0, b: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.1574, 0.1642, 0.1762}

  """
  @spec to_xyz(t(), keyword()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(color, options \\ [])

  def to_xyz(%__MODULE__{j: jp, a: ap, b: bp, alpha: alpha} = color, options)
      when is_channel(color.j) and is_channel(color.a) and is_channel(color.b) and
             is_alpha(color.alpha) do
    with {:ok, vc} <- viewing_conditions(options),
         {:ok, {x, y, z}} <- cam16_ucs_to_xyz({jp, ap, bp}, vc, color) do
      {:ok,
       %Color.XYZ{
         x: x / 100,
         y: y / 100,
         z: z / 100,
         alpha: alpha,
         illuminant: :D65,
         observer_angle: 2
       }}
    end
  end

  def to_xyz(color, _options) do
    Color.Validation.invalid(color, __MODULE__)
  end

  # ---- forward ---------------------------------------------------------------

  defp xyz_to_cam16_ucs({x, y, z}, vc) do
    %{
      d_r: d_r,
      d_g: d_g,
      d_b: d_b,
      fl: fl,
      n: n,
      nbb: nbb,
      ncb: ncb,
      z_exp: z_exp,
      a_w: a_w,
      c: c,
      nc: nc
    } = vc

    {r, g, b} = Lindbloom.rgb_to_xyz({x, y, z}, @mcat16)
    rc = d_r * r
    gc = d_g * g
    bc = d_b * b

    ra = adapt_channel(rc, fl)
    ga = adapt_channel(gc, fl)
    ba = adapt_channel(bc, fl)

    a = ra - 12 * ga / 11 + ba / 11
    b = (ra + ga - 2 * ba) / 9

    h = hue_deg(b, a)
    h_rad = h * :math.pi() / 180

    aa_big = (2 * ra + ga + ba / 20 - 0.305) * nbb
    j = 100 * :math.pow(max(aa_big / a_w, 0), c * z_exp)

    et = (:math.cos(h_rad + 2) + 3.8) / 4

    t =
      50_000 / 13 * nc * ncb * et * :math.sqrt(a * a + b * b) /
        (ra + ga + 21 * ba / 20)

    c_cam =
      :math.pow(max(t, 0), 0.9) * :math.sqrt(max(j, 0) / 100) *
        :math.pow(1.64 - :math.pow(0.29, n), 0.73)

    m = c_cam * :math.pow(fl, 0.25)

    jp = 1.7 * j / (1 + 0.007 * j)
    mp = :math.log(1 + 0.0228 * m) / 0.0228
    ap = mp * :math.cos(h_rad)
    bp = mp * :math.sin(h_rad)

    {jp, ap, bp}
  end

  # ---- inverse ---------------------------------------------------------------

  defp cam16_ucs_to_xyz({jp, ap, bp}, vc, color) do
    %{
      d_r: d_r,
      d_g: d_g,
      d_b: d_b,
      fl: fl,
      n: n,
      nbb: nbb,
      ncb: ncb,
      z_exp: z_exp,
      a_w: a_w,
      c: c,
      nc: nc
    } = vc

    mp = :math.sqrt(ap * ap + bp * bp)
    h_rad = :math.atan2(bp, ap)

    with {:ok, m} <- colorfulness(mp, color),
         {:ok, j} <- lightness(jp, color),
         c_cam = m / :math.pow(fl, 0.25),
         # Recover t from C
         denom = :math.sqrt(max(j, 0) / 100) * :math.pow(1.64 - :math.pow(0.29, n), 0.73),
         {:ok, t} <- chroma_t(c_cam, denom, color),
         et = 0.25 * (:math.cos(h_rad + 2) + 3.8),
         aa_big = :math.pow(max(j, 0) / 100, 1 / (c * z_exp)) * a_w,
         p2 = aa_big / nbb + 0.305,
         {:ok, {a, b}} <- opponents(t, h_rad, p2, nc * ncb * et, color) do
      # Solve for Ra, Ga, Ba
      ra = 460 / 1403 * p2 + 451 / 1403 * a + 288 / 1403 * b
      ga = 460 / 1403 * p2 - 891 / 1403 * a - 261 / 1403 * b
      ba = 460 / 1403 * p2 - 220 / 1403 * a - 6300 / 1403 * b

      # Invert the post-adaptation non-linearity
      rc = inverse_adapt_channel(ra, fl)
      gc = inverse_adapt_channel(ga, fl)
      bc = inverse_adapt_channel(ba, fl)

      r = rc / d_r
      g = gc / d_g
      b_lms = bc / d_b

      {:ok, Lindbloom.rgb_to_xyz({r, g, b_lms}, @mcat16_inv)}
    end
  end

  # M from M' = ln(1 + 0.0228 M) / 0.0228. A colorfulness whose
  # exponential would overflow has no XYZ.
  defp colorfulness(mp, color) do
    if 0.0228 * mp > @max_exponent do
      unrepresentable(color)
    else
      {:ok, (:math.exp(0.0228 * mp) - 1) / 0.0228}
    end
  end

  # J from J' = 1.7 J / (1 + 0.007 J). At J' = 1.7 / 0.007 the
  # denominator is zero and J is unbounded.
  defp lightness(jp, _color) when jp <= 0 do
    {:ok, 0.0}
  end

  defp lightness(jp, color) do
    denominator = 1.7 - 0.007 * jp

    if denominator == 0 do
      unrepresentable(color)
    else
      {:ok, jp / denominator}
    end
  end

  # t = (C / denom)^(1 / 0.9), taken through logarithms so that neither
  # the ratio nor the power overflows. A t too small to represent is
  # the limit t = 0 (no chroma); one too large has no XYZ.
  defp chroma_t(c_cam, denom, _color) when c_cam <= 0 or denom <= 0 do
    {:ok, 0.0}
  end

  defp chroma_t(c_cam, denom, color) do
    exponent = (:math.log(c_cam) - :math.log(denom)) / 0.9

    cond do
      exponent < -@max_exponent -> {:ok, 0.0}
      exponent > @max_exponent -> unrepresentable(color)
      true -> {:ok, :math.exp(exponent)}
    end
  end

  defp opponents(t, _h_rad, _p2, _scale, _color) when t == 0 do
    {:ok, {0.0, 0.0}}
  end

  # p1 = (50000/13) * Nc * Ncb * e_t / t  (Li et al. 2017, CAM16 inverse)
  defp opponents(t, h_rad, p2, scale, color) do
    p1 = 50_000 / 13 * scale / t
    p3 = 21 / 20
    hs = :math.sin(h_rad)
    hc = :math.cos(h_rad)

    if abs(hs) >= abs(hc) do
      denominator =
        p1 / hs + (2 + p3) * (220 / 1403) * (hc / hs) - 27 / 1403 + p3 * (6300 / 1403)

      with {:ok, b} <- solve(p2 * (2 + p3) * (460 / 1403), denominator, color) do
        {:ok, {b * hc / hs, b}}
      end
    else
      denominator =
        p1 / hc + (2 + p3) * (220 / 1403) - (27 / 1403 - p3 * (6300 / 1403)) * (hs / hc)

      with {:ok, a} <- solve(p2 * (2 + p3) * (460 / 1403), denominator, color) do
        {:ok, {a, a * hs / hc}}
      end
    end
  end

  defp solve(_numerator, denominator, color) when denominator == 0 do
    unrepresentable(color)
  end

  defp solve(numerator, denominator, _color) do
    {:ok, numerator / denominator}
  end

  defp unrepresentable(color) do
    {:error,
     %Color.InvalidColorError{
       value: color,
       space: "Color.CAM16UCS",
       reason: "has no XYZ: its CAM16 inverse is unbounded"
     }}
  end

  # ---- helpers ---------------------------------------------------------------

  defp viewing_conditions(options) do
    with :ok <- Color.Options.check_keys(options, @option_keys),
         {:ok, xyz_w} <- white(Keyword.get(options, :xyz_w, @default_xyz_w)),
         {:ok, la} <- positive(:la, Keyword.get(options, :la, @default_la)),
         {:ok, yb} <- positive(:yb, Keyword.get(options, :yb, @default_yb)),
         {:ok, surround} <- surround(Keyword.get(options, :surround, @default_surround)) do
      {:ok, conditions(xyz_w, la, yb, surround)}
    end
  end

  # Each viewing condition is a divisor or a logarithm somewhere in
  # the model, so all of them must be positive numbers.
  defp white({xw, yw, zw} = white)
       when is_number(xw) and xw > 0 and is_number(yw) and yw > 0 and is_number(zw) and zw > 0 do
    {:ok, white}
  end

  defp white(white) do
    {:error,
     %Color.InvalidArgumentError{
       argument: :xyz_w,
       value: white,
       valid: "an {x, y, z} tuple of positive numbers"
     }}
  end

  defp positive(_argument, value) when is_number(value) and value > 0 do
    {:ok, value}
  end

  defp positive(argument, value) do
    {:error,
     %Color.InvalidArgumentError{argument: argument, value: value, valid: "a positive number"}}
  end

  defp surround(name) when is_map_key(@surrounds, name) do
    {:ok, Map.fetch!(@surrounds, name)}
  end

  defp surround({f, c, nc} = surround)
       when is_number(f) and f > 0 and is_number(c) and c > 0 and is_number(nc) and nc > 0 do
    {:ok, surround}
  end

  defp surround(surround) do
    {:error,
     %Color.InvalidArgumentError{
       argument: :surround,
       value: surround,
       valid: "one of #{inspect(@surround_names)} or an {f, c, nc} tuple of positive numbers"
     }}
  end

  defp conditions({xw, yw, zw}, la, yb, {f, c, nc}) do
    {rw, gw, bw} = Lindbloom.rgb_to_xyz({xw, yw, zw}, @mcat16)

    d_base = f * (1 - 1 / 3.6 * :math.exp((-la - 42) / 92))
    d = min(max(d_base, 0.0), 1.0)
    d_r = d * yw / rw + 1 - d
    d_g = d * yw / gw + 1 - d
    d_b = d * yw / bw + 1 - d

    k = 1 / (5 * la + 1)

    fl =
      0.2 * :math.pow(k, 4) * 5 * la +
        0.1 * :math.pow(1 - :math.pow(k, 4), 2) *
          :math.pow(5 * la, 1 / 3)

    n = yb / yw
    z_exp = 1.48 + :math.sqrt(n)
    nbb = 0.725 * :math.pow(1 / n, 0.2)
    ncb = nbb

    # Compute A for the white point
    rwc = d_r * rw
    gwc = d_g * gw
    bwc = d_b * bw
    raw = adapt_channel(rwc, fl)
    gaw = adapt_channel(gwc, fl)
    baw = adapt_channel(bwc, fl)
    a_w = (2 * raw + gaw + baw / 20 - 0.305) * nbb

    %{
      d_r: d_r,
      d_g: d_g,
      d_b: d_b,
      fl: fl,
      n: n,
      nbb: nbb,
      ncb: ncb,
      z_exp: z_exp,
      a_w: a_w,
      c: c,
      nc: nc
    }
  end

  defp adapt_channel(v, fl) do
    s =
      if v >= 0 do
        1
      else
        -1
      end

    x = :math.pow(fl * abs(v) / 100, 0.42)
    s * 400 * x / (x + 27.13) + 0.1
  end

  defp inverse_adapt_channel(v, fl) do
    u = v - 0.1

    s =
      if u >= 0 do
        1
      else
        -1
      end

    abs_u = abs(u)

    if 400 - abs_u <= 0 do
      s * 0.0
    else
      t = 27.13 * abs_u / (400 - abs_u)
      s * 100 / fl * :math.pow(t, 1 / 0.42)
    end
  end

  defp hue_deg(b, a) do
    case :math.atan2(b, a) * 180 / :math.pi() do
      h when h < 0 -> h + 360
      h -> h
    end
  end
end
