defmodule Color.HSV do
  @moduledoc """
  HSV color space — hue, saturation, value.

  All channels are unit floats in `[0, 1]`. HSV is a non-linear
  reparameterisation of sRGB, so conversions to any CIE space route
  through `Color.SRGB`.

  """

  @behaviour Color.Behaviour

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:h, :s, :v, :alpha]

  @typedoc """
  A non-linear HSV reparameterisation of sRGB. All three components
  are unit floats in `[0.0, 1.0]`. Hue is one full turn over `[0,
  1]`.
  """
  @type t :: %__MODULE__{
          h: float() | nil,
          s: float() | nil,
          v: float() | nil,
          alpha: Color.Types.alpha()
        }

  @doc """
  Converts an HSV color to sRGB.

  ### Arguments

  * `hsv` is a `Color.HSV` struct. A hue outside `[0, 1]` is the same
    hue that many turns on.

  ### Returns

  * `{:ok, %Color.SRGB{}}` with unit-range channels.

  * `{:error, exception}` when `hsv` is not a `Color.HSV` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, srgb} = Color.HSV.to_srgb(%Color.HSV{h: 0.0, s: 1.0, v: 1.0})
      iex> {srgb.r, srgb.g, srgb.b}
      {1.0, 0.0, 0.0}

  """
  @spec to_srgb(t()) :: {:ok, Color.SRGB.t()} | {:error, Exception.t()}
  def to_srgb(%__MODULE__{h: _h, s: s, v: v, alpha: alpha})
      when s == 0 and is_channel(v) and is_alpha(alpha) do
    {:ok, %Color.SRGB{r: v, g: v, b: v, alpha: alpha}}
  end

  def to_srgb(%__MODULE__{h: h, s: s, v: v, alpha: alpha})
      when is_channel(h) and is_channel(s) and is_channel(v) and is_alpha(alpha) do
    var_h = Color.Validation.wrap_hue(h, 1) * 6

    var_h =
      if var_h == 6 do
        0
      else
        var_h
      end

    var_i = floor(var_h)
    var_1 = v * (1 - s)
    var_2 = v * (1 - s * (var_h - var_i))
    var_3 = v * (1 - s * (1 - (var_h - var_i)))

    {r, g, b} = sector(var_i, v, var_1, var_2, var_3)

    {:ok, %Color.SRGB{r: r, g: g, b: b, alpha: alpha}}
  end

  def to_srgb(other) do
    Color.Validation.invalid(other, __MODULE__)
  end

  # The channels in each sixth of the hue circle.
  defp sector(index, v, var_1, var_2, var_3) do
    case index do
      0 -> {v, var_3, var_1}
      1 -> {var_2, v, var_1}
      2 -> {var_1, v, var_3}
      3 -> {var_1, var_2, v}
      4 -> {var_3, var_1, v}
      _other -> {v, var_1, var_2}
    end
  end

  @doc """
  Converts an sRGB color to HSV.

  ### Arguments

  * `srgb` is a `Color.SRGB` struct with unit-range channels.

  ### Returns

  * `{:ok, %Color.HSV{}}`, or

  * `{:error, %Color.InvalidColorError{}}` for an out-of-gamut color
    whose saturation would be larger in magnitude than a channel may be.

  * `{:error, exception}` when `srgb` is not a `Color.SRGB` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, hsv} = Color.HSV.from_srgb(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0})
      iex> {hsv.h, hsv.s, hsv.v}
      {0.0, 1.0, 1.0}

  """
  @spec from_srgb(Color.SRGB.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_srgb(%Color.SRGB{r: r, g: g, b: b, alpha: alpha} = srgb)
      when is_channel(r) and is_channel(g) and is_channel(b) and is_alpha(alpha) do
    max = max(max(r, g), b)
    min = min(min(r, g), b)
    delta = max - min

    # S = delta / V. An out-of-gamut color whose largest channel is so
    # near zero that S would be larger in magnitude than a channel may
    # be is an error, rather than a quotient that overflows.
    if max != 0 and abs(delta) > abs(max) * Color.Guards.max_channel() do
      {:error,
       %Color.InvalidColorError{
         value: srgb,
         reason:
           "its HSV saturation would be larger in magnitude than #{Color.Guards.max_channel()}"
       }}
    else
      {:ok,
       %__MODULE__{h: hue(r, g, b, max, delta), s: saturation(max, delta), v: max, alpha: alpha}}
    end
  end

  def from_srgb(other) do
    Color.Validation.invalid(other, Color.SRGB)
  end

  defp saturation(max, _delta) when max == 0 do
    0.0
  end

  defp saturation(max, delta) do
    delta / max
  end

  defp hue(_r, _g, _b, _max, delta) when delta == 0 do
    0.0
  end

  defp hue(r, g, b, max, delta) when max == r do
    hue = (g - b) / delta / 6

    if hue < 0 do
      hue + 1
    else
      hue
    end
  end

  defp hue(r, g, b, max, delta) when max == g do
    ((b - r) / delta + 2) / 6
  end

  defp hue(r, g, _b, _max, delta) do
    ((r - g) / delta + 4) / 6
  end

  @doc """
  Converts an HSV color to CIE `XYZ` via sRGB.

  ### Arguments

  * `hsv` is a `Color.HSV` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged D65/2°, by way of `Color.SRGB`.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.HSV.to_xyz(%Color.HSV{h: 0.0, s: 1.0, v: 1.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.4125, 0.2127, 0.0193}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{} = hsv)
      when is_channel(hsv.h) and is_channel(hsv.s) and is_channel(hsv.v) and is_alpha(hsv.alpha) do
    with {:ok, srgb} <- to_srgb(hsv), do: Color.SRGB.to_xyz(srgb)
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color to HSV via sRGB.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.HSV{}}`, by way of `Color.SRGB`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, xyz} = Color.SRGB.to_xyz(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0})
      iex> {:ok, hsv} = Color.HSV.from_xyz(xyz)
      iex> {Float.round(hsv.h, 4), Float.round(hsv.s, 4), Float.round(hsv.v, 4)}
      {0.0, 1.0, 1.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{} = xyz) when is_valid_xyz(xyz) do
    with {:ok, srgb} <- Color.SRGB.from_xyz(xyz), do: from_srgb(srgb)
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
