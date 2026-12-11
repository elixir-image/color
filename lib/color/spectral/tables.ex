defmodule Color.Spectral.Tables do
  @moduledoc """
  Standard CIE color matching functions and illuminant spectral power
  distributions, tabulated at 5 nm intervals from 380 nm to 780 nm
  (81 samples).

  Sources:

  * **CMFs** — CIE 1931 2° and CIE 1964 10° standard observer colour
    matching functions, CIE 15:2004.

  * **D65, D50** — CIE 15:2004 Table T.1.

  * **Illuminant A** — computed at compile time from the Planckian
    radiator formula at `T = 2856 K`.

  * **Illuminant E** — flat, 100.0 at every wavelength.

  * **Illuminants B, C, F2, F7, F11** — the CIE 10 nm tables,
    interpolated linearly onto the 5 nm grid at compile time.

  All values are relative; consumers should normalise by
  `∫ S(λ) · ȳ(λ) dλ` to get `Y = 1` at the reference white.

  """

  @wavelengths for n <- 380..780//5, do: n * 1.0

  # ---- CIE 1931 2° CMFs (x̄, ȳ, z̄) ---------------------------------------
  #
  # Each row is {x_bar, y_bar, z_bar} at the wavelength in
  # `@wavelengths` at the same index.

  @cmf_1931 [
    {0.001368, 0.000039, 0.006450},
    {0.002236, 0.000064, 0.010550},
    {0.004243, 0.000120, 0.020050},
    {0.007650, 0.000217, 0.036210},
    {0.014310, 0.000396, 0.067850},
    {0.023190, 0.000640, 0.110200},
    {0.043510, 0.001210, 0.207400},
    {0.077630, 0.002180, 0.371300},
    {0.134380, 0.004000, 0.645600},
    {0.214770, 0.007300, 1.039050},
    {0.283900, 0.011600, 1.385600},
    {0.328500, 0.016840, 1.622960},
    {0.348280, 0.023000, 1.747060},
    {0.348060, 0.029800, 1.782600},
    {0.336200, 0.038000, 1.772110},
    {0.318700, 0.048000, 1.744100},
    {0.290800, 0.060000, 1.669200},
    {0.251100, 0.073900, 1.528100},
    {0.195360, 0.090980, 1.287640},
    {0.142100, 0.112600, 1.041900},
    {0.095640, 0.139020, 0.812950},
    {0.057950, 0.169300, 0.616200},
    {0.032010, 0.208020, 0.465180},
    {0.014700, 0.258600, 0.353300},
    {0.004900, 0.323000, 0.272000},
    {0.002400, 0.407300, 0.212300},
    {0.009300, 0.503000, 0.158200},
    {0.029100, 0.608200, 0.111700},
    {0.063270, 0.710000, 0.078250},
    {0.109600, 0.793200, 0.057250},
    {0.165500, 0.862000, 0.042160},
    {0.225750, 0.914850, 0.029840},
    {0.290400, 0.954000, 0.020300},
    {0.359700, 0.980300, 0.013400},
    {0.433450, 0.994950, 0.008750},
    {0.512050, 1.000000, 0.005750},
    {0.594500, 0.995000, 0.003900},
    {0.678400, 0.978600, 0.002750},
    {0.762100, 0.952000, 0.002100},
    {0.842500, 0.915400, 0.001800},
    {0.916300, 0.870000, 0.001650},
    {0.978600, 0.816300, 0.001400},
    {1.026300, 0.757000, 0.001100},
    {1.056700, 0.694900, 0.001000},
    {1.062200, 0.631000, 0.000800},
    {1.045600, 0.566800, 0.000600},
    {1.002600, 0.503000, 0.000340},
    {0.938400, 0.441200, 0.000240},
    {0.854450, 0.381000, 0.000190},
    {0.751400, 0.321000, 0.000100},
    {0.642400, 0.265000, 0.000050},
    {0.541900, 0.217000, 0.000030},
    {0.447900, 0.175000, 0.000020},
    {0.360800, 0.138200, 0.000010},
    {0.283500, 0.107000, 0.000000},
    {0.218700, 0.081600, 0.000000},
    {0.164900, 0.061000, 0.000000},
    {0.121200, 0.044580, 0.000000},
    {0.087400, 0.032000, 0.000000},
    {0.063600, 0.023200, 0.000000},
    {0.046770, 0.017000, 0.000000},
    {0.032900, 0.011920, 0.000000},
    {0.022700, 0.008210, 0.000000},
    {0.015840, 0.005723, 0.000000},
    {0.011359, 0.004102, 0.000000},
    {0.008111, 0.002929, 0.000000},
    {0.005790, 0.002091, 0.000000},
    {0.004109, 0.001484, 0.000000},
    {0.002899, 0.001047, 0.000000},
    {0.002049, 0.000740, 0.000000},
    {0.001440, 0.000520, 0.000000},
    {0.001000, 0.000361, 0.000000},
    {0.000690, 0.000249, 0.000000},
    {0.000476, 0.000172, 0.000000},
    {0.000332, 0.000120, 0.000000},
    {0.000235, 0.000085, 0.000000},
    {0.000166, 0.000060, 0.000000},
    {0.000117, 0.000042, 0.000000},
    {0.000083, 0.000030, 0.000000},
    {0.000059, 0.000021, 0.000000},
    {0.000042, 0.000015, 0.000000}
  ]

  # ---- CIE 1964 10° CMFs (x̄₁₀, ȳ₁₀, z̄₁₀) --------------------------------

  @cmf_1964 [
    {0.000160, 0.000017, 0.000705},
    {0.000662, 0.000072, 0.002928},
    {0.002362, 0.000253, 0.010482},
    {0.007242, 0.000769, 0.032344},
    {0.019110, 0.002004, 0.086011},
    {0.043400, 0.004509, 0.197120},
    {0.084736, 0.008756, 0.389366},
    {0.140638, 0.014456, 0.656760},
    {0.204492, 0.021391, 0.972542},
    {0.264737, 0.029497, 1.282500},
    {0.314679, 0.038676, 1.553480},
    {0.357719, 0.049602, 1.798500},
    {0.383734, 0.062077, 1.967280},
    {0.386726, 0.074704, 2.027300},
    {0.370702, 0.089456, 1.994800},
    {0.342957, 0.106256, 1.900700},
    {0.302273, 0.128201, 1.745370},
    {0.254085, 0.152761, 1.554900},
    {0.195618, 0.185190, 1.317560},
    {0.132349, 0.219940, 1.030200},
    {0.080507, 0.253589, 0.772125},
    {0.041072, 0.297665, 0.570060},
    {0.016172, 0.339133, 0.415254},
    {0.005132, 0.395379, 0.302356},
    {0.003816, 0.460777, 0.218502},
    {0.015444, 0.531360, 0.159249},
    {0.037465, 0.606741, 0.112044},
    {0.071358, 0.685660, 0.082248},
    {0.117749, 0.761757, 0.060709},
    {0.172953, 0.823330, 0.043050},
    {0.236491, 0.875211, 0.030451},
    {0.304213, 0.923810, 0.020584},
    {0.376772, 0.961988, 0.013676},
    {0.451584, 0.982200, 0.007918},
    {0.529826, 0.991761, 0.003988},
    {0.616053, 0.999110, 0.001091},
    {0.705224, 0.997340, 0.000000},
    {0.793832, 0.982380, 0.000000},
    {0.878655, 0.955552, 0.000000},
    {0.951162, 0.915175, 0.000000},
    {1.014160, 0.868934, 0.000000},
    {1.074300, 0.825623, 0.000000},
    {1.118520, 0.777405, 0.000000},
    {1.134300, 0.720353, 0.000000},
    {1.123990, 0.658341, 0.000000},
    {1.089100, 0.593878, 0.000000},
    {1.030480, 0.527963, 0.000000},
    {0.950740, 0.461834, 0.000000},
    {0.856297, 0.398057, 0.000000},
    {0.754930, 0.339554, 0.000000},
    {0.647467, 0.283493, 0.000000},
    {0.535110, 0.228254, 0.000000},
    {0.431567, 0.179828, 0.000000},
    {0.343690, 0.140211, 0.000000},
    {0.268329, 0.107633, 0.000000},
    {0.204300, 0.081187, 0.000000},
    {0.152568, 0.060281, 0.000000},
    {0.112210, 0.044096, 0.000000},
    {0.081261, 0.031800, 0.000000},
    {0.057930, 0.022602, 0.000000},
    {0.040851, 0.015905, 0.000000},
    {0.028623, 0.011130, 0.000000},
    {0.019941, 0.007749, 0.000000},
    {0.013842, 0.005375, 0.000000},
    {0.009577, 0.003718, 0.000000},
    {0.006605, 0.002565, 0.000000},
    {0.004553, 0.001768, 0.000000},
    {0.003145, 0.001222, 0.000000},
    {0.002175, 0.000846, 0.000000},
    {0.001506, 0.000586, 0.000000},
    {0.001045, 0.000407, 0.000000},
    {0.000727, 0.000284, 0.000000},
    {0.000508, 0.000199, 0.000000},
    {0.000356, 0.000140, 0.000000},
    {0.000251, 0.000098, 0.000000},
    {0.000178, 0.000070, 0.000000},
    {0.000126, 0.000050, 0.000000},
    {0.000090, 0.000036, 0.000000},
    {0.000065, 0.000025, 0.000000},
    {0.000046, 0.000018, 0.000000},
    {0.000033, 0.000013, 0.000000}
  ]

  # ---- Standard illuminants (relative SPDs) ---------------------------------

  @d65 [
    49.9755,
    52.3118,
    54.6482,
    68.7015,
    82.7549,
    87.1204,
    91.4860,
    92.4589,
    93.4318,
    90.0570,
    86.6823,
    95.7736,
    104.8650,
    110.9360,
    117.0080,
    117.4100,
    117.8120,
    116.3360,
    114.8610,
    115.3920,
    115.9230,
    112.3670,
    108.8110,
    109.0820,
    109.3540,
    108.5780,
    107.8020,
    106.2960,
    104.7900,
    106.2390,
    107.6890,
    106.0470,
    104.4050,
    104.2250,
    104.0460,
    102.0230,
    100.0000,
    98.1671,
    96.3342,
    96.0611,
    95.7880,
    92.2368,
    88.6856,
    89.3459,
    90.0062,
    89.8026,
    89.5991,
    88.6489,
    87.6987,
    85.4936,
    83.2886,
    83.4939,
    83.6992,
    81.8630,
    80.0268,
    80.1207,
    80.2146,
    81.2462,
    82.2778,
    80.2810,
    78.2842,
    74.0027,
    69.7213,
    70.6652,
    71.6091,
    72.9790,
    74.3490,
    67.9765,
    61.6040,
    65.7448,
    69.8856,
    72.4863,
    75.0870,
    69.3398,
    63.5927,
    55.0054,
    46.4182,
    56.6118,
    66.8054,
    65.0941,
    63.3828
  ]

  # CIE D50 SPD at 5 nm, 380..780 nm. Values from Bruce Lindbloom's
  # spectra tables (http://www.brucelindbloom.com/Spectra.html),
  # which are the canonical CIE 15.2 values.
  @d50 [
    23.94,
    26.96,
    29.99,
    39.59,
    49.31,
    52.91,
    56.51,
    58.27,
    60.03,
    58.93,
    57.82,
    66.32,
    74.82,
    81.04,
    87.25,
    88.93,
    90.61,
    90.99,
    91.37,
    93.24,
    95.11,
    93.54,
    91.96,
    93.84,
    95.72,
    96.17,
    96.61,
    96.87,
    97.13,
    99.61,
    102.10,
    101.43,
    100.75,
    101.54,
    102.32,
    101.16,
    100.00,
    98.87,
    97.74,
    98.33,
    98.92,
    96.21,
    93.50,
    95.59,
    97.69,
    98.48,
    99.27,
    99.16,
    99.04,
    97.38,
    95.72,
    97.29,
    98.86,
    97.26,
    95.67,
    96.93,
    98.19,
    100.60,
    103.00,
    101.07,
    99.13,
    93.26,
    87.38,
    89.49,
    91.60,
    92.25,
    92.89,
    84.87,
    76.85,
    81.68,
    86.51,
    89.55,
    92.58,
    85.40,
    78.23,
    67.96,
    57.69,
    70.31,
    82.92,
    80.60,
    78.27
  ]

  # Equal-energy illuminant E — flat SPD at 100.0 for every wavelength.
  @e List.duplicate(100.0, 81)

  # Illuminant A — tungsten, Planckian at T = 2856 K.
  # Computed once here from the CIE formula so we avoid runtime cost.
  @a (for lambda <- @wavelengths do
        n = 560.0 / lambda
        num = :math.exp(1.435e7 / (2848 * 560)) - 1
        den = :math.exp(1.435e7 / (2848 * lambda)) - 1
        100.0 * :math.pow(n, 5) * num / den
      end)

  # Illuminants B, C, F2, F7, F11 are tabulated at 10 nm intervals from
  # 340 nm to 830 nm (50 samples). Values from the standard CIE tables
  # as reproduced in python-colormath. We store the native 10 nm data
  # and linearly interpolate onto our 5 nm 380–780 grid at compile time.
  #
  # B and C are obsolete daylight simulators (CIE 15.2). F2, F7, F11 are
  # standard fluorescent illuminants from CIE 15:2004 — F7 is a D65
  # simulator, F2 a cool white, F11 a narrow-band triphosphor. The
  # F-series SPDs have emission spikes that are poorly represented at
  # 10 nm, and linear interpolation does not recover sub-10 nm features.
  # If you need sub-10 nm accuracy, supply your own SPD.

  @spd_10nm_start 340
  @spd_10nm_step 10

  @b_10nm [
    2.40,
    5.60,
    9.60,
    15.20,
    22.40,
    31.30,
    41.30,
    52.10,
    63.20,
    73.10,
    80.80,
    85.40,
    88.30,
    92.00,
    95.20,
    96.50,
    94.20,
    90.70,
    89.50,
    92.20,
    96.90,
    101.00,
    102.80,
    102.60,
    101.00,
    99.20,
    98.00,
    98.50,
    99.70,
    101.00,
    102.20,
    103.90,
    105.00,
    104.90,
    103.90,
    101.60,
    99.10,
    96.20,
    92.90,
    89.40,
    86.90,
    85.20,
    84.70,
    85.40,
    0.00,
    0.00,
    0.00,
    0.00,
    0.00,
    0.00
  ]

  @c_10nm [
    2.70,
    7.00,
    12.90,
    21.40,
    33.00,
    47.40,
    63.30,
    80.60,
    98.10,
    112.40,
    121.50,
    124.00,
    123.10,
    123.80,
    123.90,
    120.70,
    112.10,
    102.30,
    96.90,
    98.00,
    102.10,
    105.20,
    105.30,
    102.30,
    97.80,
    93.20,
    89.70,
    88.40,
    88.10,
    88.00,
    87.80,
    88.20,
    87.90,
    86.30,
    84.00,
    80.20,
    76.30,
    72.40,
    68.30,
    64.40,
    61.50,
    59.20,
    58.10,
    58.20,
    0.00,
    0.00,
    0.00,
    0.00,
    0.00,
    0.00
  ]

  @f2_10nm [
    0.00,
    0.00,
    0.00,
    0.00,
    1.18,
    1.84,
    3.44,
    3.85,
    4.19,
    5.06,
    11.81,
    6.63,
    7.19,
    7.54,
    7.65,
    7.62,
    7.28,
    7.05,
    7.16,
    8.04,
    10.01,
    16.64,
    16.16,
    18.62,
    22.79,
    18.66,
    16.54,
    13.80,
    10.95,
    8.40,
    6.31,
    4.68,
    3.45,
    2.55,
    1.89,
    1.53,
    1.10,
    0.88,
    0.68,
    0.56,
    0.51,
    0.47,
    0.46,
    0.40,
    0.27,
    0.00,
    0.00,
    0.00,
    0.00,
    0.00
  ]

  @f7_10nm [
    0.00,
    0.00,
    0.00,
    0.00,
    2.56,
    3.84,
    6.15,
    7.37,
    7.71,
    9.15,
    17.52,
    12.00,
    13.08,
    13.71,
    13.95,
    13.82,
    13.43,
    13.08,
    12.78,
    12.44,
    12.26,
    17.05,
    12.58,
    12.83,
    16.75,
    12.67,
    12.19,
    11.60,
    11.12,
    10.76,
    10.11,
    10.02,
    9.87,
    7.27,
    5.83,
    5.04,
    4.12,
    3.46,
    2.73,
    2.25,
    1.90,
    1.62,
    1.45,
    1.17,
    0.81,
    0.00,
    0.00,
    0.00,
    0.00,
    0.00
  ]

  @f11_10nm [
    0.00,
    0.00,
    0.00,
    0.00,
    0.91,
    0.46,
    1.29,
    1.59,
    2.46,
    4.49,
    12.13,
    7.19,
    6.72,
    5.46,
    5.66,
    14.96,
    4.72,
    1.47,
    0.89,
    1.18,
    39.59,
    32.61,
    2.83,
    1.67,
    11.28,
    12.73,
    7.33,
    55.27,
    13.18,
    12.26,
    2.07,
    3.58,
    2.48,
    1.54,
    1.46,
    2.00,
    1.35,
    5.58,
    0.57,
    0.23,
    0.24,
    0.20,
    0.32,
    0.16,
    0.09,
    0.00,
    0.00,
    0.00,
    0.00,
    0.00
  ]

  # Linearly interpolates a 10 nm list (from @spd_10nm_start to
  # @spd_10nm_start + 10 · (n - 1) nm) onto the module's 5 nm 380–780 grid.
  # Samples outside the source range are zero.
  interpolate_10nm_to_5nm = fn values ->
    start = @spd_10nm_start
    step = @spd_10nm_step
    max_wavelength = start + (length(values) - 1) * step
    tuple = List.to_tuple(values)

    for lambda <- @wavelengths do
      lambda_i = :erlang.trunc(lambda)

      if lambda_i < start or lambda_i > max_wavelength do
        0.0
      else
        offset = lambda_i - start
        q = div(offset, step)
        r = offset - q * step

        if r == 0 do
          :erlang.element(q + 1, tuple)
        else
          v1 = :erlang.element(q + 1, tuple)
          v2 = :erlang.element(q + 2, tuple)
          v1 + r / step * (v2 - v1)
        end
      end
    end
  end

  @b interpolate_10nm_to_5nm.(@b_10nm)
  @c interpolate_10nm_to_5nm.(@c_10nm)
  @f2 interpolate_10nm_to_5nm.(@f2_10nm)
  @f7 interpolate_10nm_to_5nm.(@f7_10nm)
  @f11 interpolate_10nm_to_5nm.(@f11_10nm)

  @illuminants %{
    D65: @d65,
    D50: @d50,
    E: @e,
    A: @a,
    B: @b,
    C: @c,
    F2: @f2,
    F7: @f7,
    F11: @f11
  }

  @doc """
  Returns the wavelengths, in nanometres, at which every table is
  sampled.

  ### Returns

  * A list of 81 floats from `380.0` to `780.0` in steps of `5.0`.

  ### Example

      iex> Color.Spectral.Tables.wavelengths() |> Enum.take(3)
      [380.0, 385.0, 390.0]

  """
  @spec wavelengths() :: [float()]
  def wavelengths do
    @wavelengths
  end

  @doc """
  Returns the number of samples in every table.

  ### Returns

  * The integer `81`.

  ### Example

      iex> Color.Spectral.Tables.wavelength_count()
      81

  """
  @spec wavelength_count() :: pos_integer()
  def wavelength_count do
    length(@wavelengths)
  end

  @doc """
  Returns the CIE 1931 2° standard observer color matching functions.

  ### Returns

  * A list of 81 `{x̄, ȳ, z̄}` tuples, one per wavelength in
    `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.cmf_1931() |> Enum.at(24)
      {0.0049, 0.323, 0.272}

  """
  @spec cmf_1931() :: [{float(), float(), float()}]
  def cmf_1931 do
    @cmf_1931
  end

  @doc """
  Returns the CIE 1964 10° standard observer color matching functions.

  ### Returns

  * A list of 81 `{x̄₁₀, ȳ₁₀, z̄₁₀}` tuples, one per wavelength in
    `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.cmf_1964() |> Enum.at(24)
      {0.003816, 0.460777, 0.218502}

  """
  @spec cmf_1964() :: [{float(), float(), float()}]
  def cmf_1964 do
    @cmf_1964
  end

  @doc """
  Returns the relative spectral power distribution of CIE illuminant
  D65.

  ### Returns

  * A list of 81 floats, one per wavelength in `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.d65() |> Enum.at(24)
      109.354

  """
  @spec d65() :: [float()]
  def d65 do
    @d65
  end

  @doc """
  Returns the relative spectral power distribution of CIE illuminant
  D50.

  ### Returns

  * A list of 81 floats, one per wavelength in `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.d50() |> Enum.at(24)
      95.72

  """
  @spec d50() :: [float()]
  def d50 do
    @d50
  end

  @doc """
  Returns the spectral power distribution of the equal-energy illuminant
  E.

  ### Returns

  * A list of 81 floats, each `100.0`.

  ### Example

      iex> Color.Spectral.Tables.e() |> Enum.uniq()
      [100.0]

  """
  @spec e() :: [float()]
  def e do
    @e
  end

  @doc """
  Returns the relative spectral power distribution of CIE illuminant A,
  a Planckian radiator at 2856 K.

  ### Returns

  * A list of 81 floats, one per wavelength in `wavelengths/0`,
    normalised to `100.0` at 560 nm.

  ### Example

      iex> Color.Spectral.Tables.a() |> Enum.at(24) |> Float.round(2)
      59.86

  """
  @spec a() :: [float()]
  def a do
    @a
  end

  @doc """
  Returns the relative spectral power distribution of CIE illuminant B,
  an obsolete direct-sunlight simulator.

  ### Returns

  * A list of 81 floats, one per wavelength in `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.b() |> Enum.at(24)
      94.2

  """
  @spec b() :: [float()]
  def b do
    @b
  end

  @doc """
  Returns the relative spectral power distribution of CIE illuminant C,
  an obsolete average-daylight simulator.

  ### Returns

  * A list of 81 floats, one per wavelength in `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.c() |> Enum.at(24)
      112.1

  """
  @spec c() :: [float()]
  def c do
    @c
  end

  @doc """
  Returns the relative spectral power distribution of CIE illuminant F2,
  a cool white fluorescent lamp.

  ### Returns

  * A list of 81 floats, one per wavelength in `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.f2() |> Enum.at(24)
      7.28

  """
  @spec f2() :: [float()]
  def f2 do
    @f2
  end

  @doc """
  Returns the relative spectral power distribution of CIE illuminant F7,
  a broadband fluorescent D65 simulator.

  ### Returns

  * A list of 81 floats, one per wavelength in `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.f7() |> Enum.at(24)
      13.43

  """
  @spec f7() :: [float()]
  def f7 do
    @f7
  end

  @doc """
  Returns the relative spectral power distribution of CIE illuminant
  F11, a narrow-band triphosphor fluorescent lamp.

  ### Returns

  * A list of 81 floats, one per wavelength in `wavelengths/0`.

  ### Example

      iex> Color.Spectral.Tables.f11() |> Enum.at(24)
      4.72

  """
  @spec f11() :: [float()]
  def f11 do
    @f11
  end

  @doc """
  Returns every tabulated illuminant's spectral power distribution,
  keyed by name.

  ### Returns

  * A map from the illuminant atoms `:A`, `:B`, `:C`, `:D50`, `:D65`,
    `:E`, `:F2`, `:F7` and `:F11` to their lists of 81 floats.

  ### Example

      iex> Color.Spectral.Tables.illuminants() |> Map.keys() |> Enum.sort()
      [:A, :B, :C, :D50, :D65, :E, :F11, :F2, :F7]

  """
  @spec illuminants() :: %{atom() => [float()]}
  def illuminants do
    @illuminants
  end
end
