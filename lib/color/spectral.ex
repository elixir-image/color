defmodule Color.Spectral do
  @moduledoc """
  Spectral power distributions, spectral reflectances, and spectrum →
  XYZ integration.

  A `Color.Spectral` struct holds a list of wavelengths (in nm) and a
  matching list of values. For **emissive** sources the values are
  absolute or relative spectral power. For **reflective** samples the
  values are the per-wavelength reflectance in `[0.0, 1.0]`.

  The module provides:

  * `illuminant/1` — well-known CIE illuminants (`:D65`, `:D50`, `:A`,
    `:B`, `:C`, `:E`, `:F2`, `:F7`, `:F11`) as ready-to-use SPDs.

  * `blackbody/1` — a Planckian (blackbody) SPD at any colour temperature.

  * `cmf/1` — the CIE 1931 2° (default) and CIE 1964 10° standard
    observer colour matching functions.

  * `to_xyz/1,2` — integrates an SPD against a CMF to produce a
    `Color.XYZ` struct. The `Y` component is normalised to `1.0` for
    the chosen illuminant's reference white (so this matches the rest
    of the library's convention).

  * `reflectance_to_xyz/3` — multiplies a reflectance SPD by an
    illuminant SPD, then integrates. This is what you use for paint
    samples, fabric, printed swatches, etc.

  * `metamerism/4` — compares two spectral samples under two
    illuminants to detect metamers: pairs that match under one light
    and diverge under another.

  The standard tables are at 5 nm intervals from 380 nm to 780 nm
  (81 samples). All the built-in data lives in
  `Color.Spectral.Tables`. If you load a sample with a different
  wavelength grid, `to_xyz/2` will linearly interpolate it onto the
  5 nm grid before integrating.

  """

  alias Color.Spectral.Tables

  # The illuminants with spectral data in `Color.Spectral.Tables`.
  @spectral_illuminants [:D65, :D50, :A, :B, :C, :E, :F2, :F7, :F11]

  @observers [2, 10]

  defstruct [:wavelengths, :values]

  @type t :: %__MODULE__{
          wavelengths: [number()],
          values: [number()]
        }

  @doc """
  Returns a `Color.Spectral` struct for a named CIE illuminant.

  `:D65`, `:D50` and `:A` are tabulated natively at 5 nm. `:B`, `:C`,
  `:F2`, `:F7` and `:F11` originate from 10 nm published values and
  are linearly interpolated onto the 5 nm grid, so they should be
  treated as reference-grade but not sub-10 nm accurate — in
  particular the F-series emission spikes are under-represented. For
  higher precision, pass a user-supplied SPD directly to `to_xyz/2`.

  ### Arguments

  * `name` is one of `:D65`, `:D50`, `:A`, `:B`, `:C`, `:E`, `:F2`,
    `:F7`, `:F11`.

  ### Returns

  * A `Color.Spectral` struct with 81 samples at 5 nm from 380 to
    780 nm.

  ### Examples

      iex> spd = Color.Spectral.illuminant(:D65)
      iex> length(spd.wavelengths)
      81

      iex> spd = Color.Spectral.illuminant(:E)
      iex> Enum.uniq(spd.values)
      [100.0]

      iex> spd = Color.Spectral.illuminant(:F7)
      iex> length(spd.values)
      81

  """
  @type illuminant_name :: :D65 | :D50 | :A | :B | :C | :E | :F2 | :F7 | :F11

  @spec illuminant(illuminant_name()) :: t()
  def illuminant(name) when name in @spectral_illuminants do
    %__MODULE__{
      wavelengths: Tables.wavelengths(),
      values: Map.fetch!(Tables.illuminants(), name)
    }
  end

  @doc """
  Returns a Planckian (blackbody) SPD at the given colour temperature.

  The relative spectral power is computed from Planck's law normalised
  to `100.0` at 560 nm, matching the convention used by the CIE's
  Illuminant A definition (which is itself a Planckian at 2856 K).

  ### Arguments

  * `temperature` is the colour temperature in kelvin. Must be positive.
    Typical values: `2700` (warm white LED), `3200` (tungsten),
    `4000` (neutral), `5000` (horizon), `6504` (D65 equivalent),
    `10_000` (cool).

  ### Returns

  * A `Color.Spectral` struct with 81 samples at 5 nm from 380 to
    780 nm.

  ### Examples

      iex> spd = Color.Spectral.blackbody(2856)
      iex> length(spd.values)
      81

      iex> spd = Color.Spectral.blackbody(6504)
      iex> {:ok, xyz} = Color.Spectral.to_xyz(spd)
      iex> Float.round(xyz.y, 4)
      1.0

  """
  @spec blackbody(number()) :: t()
  def blackbody(temperature) when is_number(temperature) and temperature > 0 do
    # Planck's second radiation constant in nm·K.
    # credo:disable-for-next-line Credo.Check.Readability.LargeNumbers
    c2 = 1.4388e7

    values =
      for lambda <- Tables.wavelengths() do
        n = 560.0 / lambda
        num = :math.exp(c2 / (temperature * 560)) - 1
        den = :math.exp(c2 / (temperature * lambda)) - 1
        100.0 * :math.pow(n, 5) * num / den
      end

    %__MODULE__{wavelengths: Tables.wavelengths(), values: values}
  end

  @doc """
  Returns the CIE standard observer colour matching functions as three
  `Color.Spectral` structs (`{x_bar, y_bar, z_bar}`).

  ### Arguments

  * `observer_angle` is `2` (CIE 1931) or `10` (CIE 1964). Defaults
    to `2`.

  ### Returns

  * A `{x_bar, y_bar, z_bar}` tuple of `Color.Spectral` structs.

  ### Example

      iex> {x, y, z} = Color.Spectral.cmf()
      iex> {length(x.values), length(y.values), length(z.values)}
      {81, 81, 81}

  """
  @spec cmf(2 | 10) :: {t(), t(), t()}
  def cmf(observer_angle \\ 2)

  def cmf(2) do
    unpack_cmf(Tables.cmf_1931())
  end

  def cmf(10) do
    unpack_cmf(Tables.cmf_1964())
  end

  defp unpack_cmf(rows) do
    wavelengths = Tables.wavelengths()

    {x_vals, y_vals, z_vals} =
      Enum.reduce(rows, {[], [], []}, fn {x, y, z}, {xs, ys, zs} ->
        {[x | xs], [y | ys], [z | zs]}
      end)

    {
      %__MODULE__{wavelengths: wavelengths, values: Enum.reverse(x_vals)},
      %__MODULE__{wavelengths: wavelengths, values: Enum.reverse(y_vals)},
      %__MODULE__{wavelengths: wavelengths, values: Enum.reverse(z_vals)}
    }
  end

  @doc """
  Converts a spectral power distribution to a CIE `XYZ` tristimulus.

  This is the general formula used for emissive sources (monitors,
  LEDs, light bulbs):

      X = k · Σ S(λ) · x̄(λ)
      Y = k · Σ S(λ) · ȳ(λ)
      Z = k · Σ S(λ) · z̄(λ)

  where the normalising constant `k = 1 / Σ S(λ) · ȳ(λ)` so `Y = 1.0`
  at the source's own white point.

  ### Arguments

  * `spd` is a `Color.Spectral` struct representing the source's
    spectral power distribution.

  * `options` is a keyword list.

  ### Options

  * `:observer` is `2` or `10`. Defaults to `2`.

  * `:illuminant` tags the resulting `Color.XYZ` struct. Any
    illuminant `Color.Tristimulus` knows is accepted. Defaults to
    `:D65`. This does **not** normalise the result against that
    illuminant — use `reflectance_to_xyz/3` for that case.

  ### Returns

  * `{:ok, %Color.XYZ{}}`, or

  * `{:error, %Color.InvalidArgumentError{}}` when `spd` is not a
    `Color.Spectral` struct, its wavelengths and values are empty, of
    different lengths, not numbers or not in increasing order, it has
    no positive luminance between 380 and 780 nm, or an option is
    unknown or invalid, or

  * `{:error, %Color.UnknownIlluminantError{}}` for an unknown
    `:illuminant`.

  ### Examples

      iex> d65 = Color.Spectral.illuminant(:D65)
      iex> {:ok, xyz} = Color.Spectral.to_xyz(d65)
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9504, 1.0, 1.0888}

      iex> a = Color.Spectral.illuminant(:A)
      iex> {:ok, xyz} = Color.Spectral.to_xyz(a, illuminant: :A)
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {1.0985, 1.0, 0.3558}

      iex> {:error, %Color.InvalidArgumentError{argument: :values}} =
      ...>   Color.Spectral.to_xyz(%Color.Spectral{wavelengths: [400, 500, 600], values: [1.0, 1.0]})

  """
  @spec to_xyz(t(), keyword()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(spd, options \\ [])

  def to_xyz(%__MODULE__{} = spd, options) do
    with :ok <- Color.Options.check_keys(options, [:observer, :illuminant]),
         {:ok, observer} <- observer(options),
         {:ok, illuminant} <- tag_illuminant(options, observer),
         {:ok, spd} <- validate(spd) do
      emissive_xyz(spd, observer, illuminant)
    end
  end

  def to_xyz(spd, _options) do
    {:error, not_a_spectrum(spd)}
  end

  defp emissive_xyz(spd, observer, illuminant) do
    {x_bar, y_bar, z_bar} = cmf(observer)
    values = resample(spd, Tables.wavelengths())

    {sum_x, sum_y, sum_z} =
      Enum.zip([values, x_bar.values, y_bar.values, z_bar.values])
      |> Enum.reduce({0.0, 0.0, 0.0}, fn {v, x, y, z}, {sx, sy, sz} ->
        {sx + v * x, sy + v * y, sz + v * z}
      end)

    # Normalise so Y = 1.0 at the source's own output (i.e. the
    # chromaticity comes out correctly and the luminance matches our
    # Y = 1.0 reference-white convention). A spectrum with no positive
    # luminance in 380–780 nm has no chromaticity to normalise.
    if sum_y > 0 do
      k = 1.0 / sum_y

      {:ok,
       %Color.XYZ{
         x: k * sum_x,
         y: 1.0,
         z: k * sum_z,
         illuminant: illuminant,
         observer_angle: observer
       }}
    else
      {:error,
       %Color.InvalidArgumentError{
         argument: :spd,
         value: spd,
         valid: "a spectrum with positive luminance between 380 and 780 nm"
       }}
    end
  end

  @doc """
  Converts a spectral **reflectance** sample under a specific
  illuminant to a CIE `XYZ` tristimulus.

  This is the formula used for paint chips, fabric swatches, printed
  samples, and anything else that reflects rather than emits light:

      X = k · Σ R(λ) · I(λ) · x̄(λ)
      Y = k · Σ R(λ) · I(λ) · ȳ(λ)
      Z = k · Σ R(λ) · I(λ) · z̄(λ)

  where the normalising constant `k = 1 / Σ I(λ) · ȳ(λ)` so `Y = 1.0`
  for a perfect (100% reflective) diffuser under the same illuminant.

  ### Arguments

  * `reflectance` is a `Color.Spectral` struct whose values are in
    `[0.0, 1.0]`.

  * `illuminant_name` is one of the atoms accepted by `illuminant/1`
    (`:D65`, `:D50`, `:A`, `:B`, `:C`, `:E`, `:F2`, `:F7`, `:F11`).
    Defaults to `:D65`.

  * `options` is a keyword list.

  ### Options

  * `:observer` is `2` or `10`. Defaults to `2`.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged with the chosen illuminant, or

  * `{:error, %Color.InvalidArgumentError{}}` when `reflectance` is
    not a `Color.Spectral` struct, its wavelengths and values are
    empty, of different lengths, not numbers or not in increasing
    order, or an option is unknown or invalid, or

  * `{:error, %Color.UnknownIlluminantError{}}` when
    `illuminant_name` is not one of the illuminants above.

  ### Examples

      iex> perfect_diffuser = %Color.Spectral{
      ...>   wavelengths: Color.Spectral.Tables.wavelengths(),
      ...>   values: List.duplicate(1.0, 81)
      ...> }
      iex> {:ok, xyz} = Color.Spectral.reflectance_to_xyz(perfect_diffuser, :D65)
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9504, 1.0, 1.0888}

      iex> {:ok, xyz} = Color.Spectral.reflectance_to_xyz(%Color.Spectral{
      ...>   wavelengths: Color.Spectral.Tables.wavelengths(),
      ...>   values: List.duplicate(1.0, 81)
      ...> }, :D50)
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9642, 1.0, 0.8251}

      iex> {:error, %Color.UnknownIlluminantError{illuminant: :D75}} =
      ...>   Color.Spectral.reflectance_to_xyz(Color.Spectral.illuminant(:E), :D75)

  """
  @spec reflectance_to_xyz(t(), illuminant_name(), keyword()) ::
          {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def reflectance_to_xyz(reflectance, illuminant_name \\ :D65, options \\ [])

  def reflectance_to_xyz(%__MODULE__{} = reflectance, illuminant_name, options) do
    with :ok <- Color.Options.check_keys(options, [:observer]),
         {:ok, observer} <- observer(options),
         {:ok, illuminant_spd} <- illuminant_values(illuminant_name),
         {:ok, reflectance} <- validate(reflectance) do
      {:ok, reflective_xyz(reflectance, illuminant_name, illuminant_spd, observer)}
    end
  end

  def reflectance_to_xyz(reflectance, _illuminant_name, _options) do
    {:error, not_a_spectrum(reflectance)}
  end

  defp reflective_xyz(reflectance, illuminant_name, illuminant_spd, observer) do
    {x_bar, y_bar, z_bar} = cmf(observer)
    r_vals = resample(reflectance, Tables.wavelengths())

    {sum_x, sum_y, sum_z, sum_n} =
      Enum.zip([r_vals, illuminant_spd, x_bar.values, y_bar.values, z_bar.values])
      |> Enum.reduce({0.0, 0.0, 0.0, 0.0}, fn {r, i, x, y, z}, {sx, sy, sz, sn} ->
        product = r * i
        {sx + product * x, sy + product * y, sz + product * z, sn + i * y}
      end)

    k = 1.0 / sum_n

    %Color.XYZ{
      x: k * sum_x,
      y: k * sum_y,
      z: k * sum_z,
      illuminant: illuminant_name,
      observer_angle: observer
    }
  end

  @doc """
  Computes a metamerism index between two spectral reflectance
  samples under two different illuminants.

  Two samples that match under illuminant `a` (same XYZ or very
  close) may diverge visibly under illuminant `b`. The returned
  value is the CIEDE2000 ΔE between their appearances under the
  second illuminant — larger is "more metameric".

  ### Arguments

  * `sample_a` is a `Color.Spectral` reflectance.

  * `sample_b` is a `Color.Spectral` reflectance.

  * `reference` is the illuminant under which the samples match
    (for example `:D65`).

  * `test` is the illuminant under which to measure divergence (for
    example `:A` — tungsten light — is the classic test illuminant).

  ### Returns

  * `{:ok, delta_e}` with `delta_e` as a non-negative float
    (CIEDE2000), or

  * `{:error, exception}` when a sample or an illuminant is invalid,
    as for `reflectance_to_xyz/3`.

  ### Example

      iex> a = %Color.Spectral{
      ...>   wavelengths: Color.Spectral.Tables.wavelengths(),
      ...>   values: List.duplicate(0.5, 81)
      ...> }
      iex> {:ok, de} = Color.Spectral.metamerism(a, a, :D65, :A)
      iex> de
      0.0

  """
  @spec metamerism(t(), t(), illuminant_name(), illuminant_name()) ::
          {:ok, float()} | {:error, Exception.t()}
  def metamerism(
        %__MODULE__{} = sample_a,
        %__MODULE__{} = sample_b,
        reference,
        test
      ) do
    with {:ok, _ref_a} <- reflectance_to_xyz(sample_a, reference),
         {:ok, _ref_b} <- reflectance_to_xyz(sample_b, reference),
         {:ok, test_a} <- reflectance_to_xyz(sample_a, test),
         {:ok, test_b} <- reflectance_to_xyz(sample_b, test) do
      {:ok, Color.Distance.delta_e_2000(test_a, test_b)}
    end
  end

  def metamerism(%__MODULE__{}, sample_b, _reference, _test) do
    {:error, not_a_spectrum(sample_b)}
  end

  def metamerism(sample_a, _sample_b, _reference, _test) do
    {:error, not_a_spectrum(sample_a)}
  end

  # ---- validation ----------------------------------------------------------

  defp observer(options) do
    observer = Keyword.get(options, :observer, 2)

    if observer in @observers do
      {:ok, observer}
    else
      {:error,
       %Color.InvalidArgumentError{argument: :observer, value: observer, valid: @observers}}
    end
  end

  # The `:illuminant` of `to_xyz/2` only tags the result, so any
  # illuminant the library has a white point for is accepted.
  defp tag_illuminant(options, observer) do
    with {:ok, illuminant} <-
           Color.Tristimulus.validate_illuminant(Keyword.get(options, :illuminant, :D65)),
         {:ok, _white} <- Color.Tristimulus.tristimulus(illuminant, observer) do
      {:ok, illuminant}
    end
  end

  defp illuminant_values(name) when name in @spectral_illuminants do
    {:ok, Map.fetch!(Tables.illuminants(), name)}
  end

  defp illuminant_values(name) do
    {:error, %Color.UnknownIlluminantError{illuminant: name, valid: @spectral_illuminants}}
  end

  # A spectrum has one number for each wavelength, and wavelengths that
  # increase, which is what `resample/2` interpolates between.
  defp validate(%__MODULE__{wavelengths: [_ | _] = ws, values: [_ | _] = vs} = spd) do
    with :ok <- same_length(ws, vs),
         :ok <- all_numbers(ws, :wavelengths),
         :ok <- all_numbers(vs, :values),
         :ok <- increasing(ws) do
      {:ok, spd}
    end
  end

  defp validate(spd) do
    {:error,
     %Color.InvalidArgumentError{
       argument: :spd,
       value: spd,
       valid: "a spectrum with non-empty lists of wavelengths and values"
     }}
  end

  defp same_length(ws, vs) do
    wavelength_count = length(ws)
    value_count = length(vs)

    if wavelength_count == value_count do
      :ok
    else
      {:error,
       %Color.InvalidArgumentError{
         argument: :values,
         value: "#{value_count} values",
         valid: "one value for each of the #{wavelength_count} wavelengths"
       }}
    end
  end

  defp all_numbers(list, argument) do
    case Enum.reject(list, &is_number/1) do
      [] ->
        :ok

      [other | _rest] ->
        {:error, %Color.InvalidArgumentError{argument: argument, value: other, valid: "a number"}}
    end
  end

  defp increasing([first | rest]) do
    out_of_order =
      rest
      |> Enum.zip([first | rest])
      |> Enum.find(fn {wavelength, previous} -> wavelength <= previous end)

    case out_of_order do
      nil ->
        :ok

      {wavelength, _previous} ->
        {:error,
         %Color.InvalidArgumentError{
           argument: :wavelengths,
           value: wavelength,
           valid: "wavelengths in increasing order"
         }}
    end
  end

  defp not_a_spectrum(value) do
    %Color.InvalidArgumentError{argument: :spd, value: value, valid: "a %Color.Spectral{} struct"}
  end

  # ---- resampling ----------------------------------------------------------

  @doc """
  Resamples a spectral struct onto a new wavelength grid via linear
  interpolation. Samples outside the source range are extrapolated
  as zero.

  ### Arguments

  * `spd` is a `Color.Spectral` struct.

  * `grid` is a list of wavelengths in nm.

  ### Returns

  * A list of values corresponding to each grid point.

  ### Example

      iex> spd = %Color.Spectral{wavelengths: [400.0, 500.0], values: [0.0, 1.0]}
      iex> Color.Spectral.resample(spd, [450.0, 375.0, 550.0])
      [0.5, 0.0, 0.0]

  """
  @spec resample(t(), [number()]) :: [number()]
  def resample(%__MODULE__{wavelengths: ws, values: vs} = spd, grid) do
    if ws == grid do
      vs
    else
      pairs = Enum.zip(ws, vs)
      Enum.map(grid, fn lambda -> interpolate(pairs, lambda) end)
    end
    |> tap(fn _ -> spd end)
  end

  defp interpolate([], _lambda) do
    0.0
  end

  defp interpolate([{w, v}], lambda) when w == lambda do
    v
  end

  defp interpolate([{_w, _v}], _lambda) do
    0.0
  end

  defp interpolate([{w1, v1}, {w2, v2} | rest], lambda) do
    cond do
      lambda < w1 ->
        0.0

      lambda <= w2 ->
        if w2 == w1 do
          v1
        else
          t = (lambda - w1) / (w2 - w1)
          v1 + t * (v2 - v1)
        end

      true ->
        interpolate([{w2, v2} | rest], lambda)
    end
  end
end
