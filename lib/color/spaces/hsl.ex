defmodule Color.HSL do
  @moduledoc """
  HSL color space — hue, saturation, lightness.

  All channels are unit floats in `[0, 1]`. HSL is a non-linear
  reparameterisation of sRGB, so conversions to any CIE space route
  through `Color.SRGB`.

  """

  @behaviour Color.Behaviour

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:h, :s, :l, :alpha]

  @typedoc """
  A non-linear HSL reparameterisation of sRGB. All three components
  are unit floats: `h` in `[0.0, 1.0]` (one full turn), `s` and `l`
  in `[0.0, 1.0]`.
  """
  @type t :: %__MODULE__{
          h: float() | nil,
          s: float() | nil,
          l: float() | nil,
          alpha: Color.Types.alpha()
        }

  @doc """
  Converts an HSL color to sRGB.

  ### Arguments

  * `hsl` is a `Color.HSL` struct. A hue outside `[0, 1]` is the same
    hue that many turns on.

  ### Returns

  * `{:ok, %Color.SRGB{}}` with unit-range channels.

  * `{:error, exception}` when `hsl` is not a `Color.HSL` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, srgb} = Color.HSL.to_srgb(%Color.HSL{h: 0.0, s: 1.0, l: 0.5})
      iex> {srgb.r, srgb.g, srgb.b}
      {1.0, 0.0, 0.0}

  """
  @spec to_srgb(t()) :: {:ok, Color.SRGB.t()} | {:error, Exception.t()}
  def to_srgb(%__MODULE__{h: _h, s: s, l: l, alpha: alpha})
      when s == 0 and is_channel(l) and is_alpha(alpha) do
    {:ok, %Color.SRGB{r: l, g: l, b: l, alpha: alpha}}
  end

  def to_srgb(%__MODULE__{h: h, s: s, l: l, alpha: alpha})
      when is_channel(h) and is_channel(s) and is_channel(l) and is_alpha(alpha) do
    h = Color.Validation.wrap_hue(h, 1)

    var_2 =
      if l < 0.5 do
        l * (1 + s)
      else
        l + s - s * l
      end

    var_1 = 2 * l - var_2

    r = hue_to_rgb(var_1, var_2, h + 1 / 3)
    g = hue_to_rgb(var_1, var_2, h)
    b = hue_to_rgb(var_1, var_2, h - 1 / 3)

    {:ok, %Color.SRGB{r: r, g: g, b: b, alpha: alpha}}
  end

  def to_srgb(other) do
    Color.Validation.invalid(other, __MODULE__)
  end

  @doc """
  Converts an sRGB color to HSL.

  ### Arguments

  * `srgb` is a `Color.SRGB` struct with unit-range channels.

  ### Returns

  * `{:ok, %Color.HSL{}}`.

  * `{:error, exception}` when `srgb` is not a `Color.SRGB` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, hsl} = Color.HSL.from_srgb(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0})
      iex> {hsl.h, hsl.s, hsl.l}
      {0.0, 1.0, 0.5}

  """
  @spec from_srgb(Color.SRGB.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_srgb(%Color.SRGB{r: r, g: g, b: b, alpha: alpha})
      when is_channel(r) and is_channel(g) and is_channel(b) and is_alpha(alpha) do
    max = max(max(r, g), b)
    min = min(min(r, g), b)
    delta = max - min
    l = (max + min) / 2

    # The saturation is CSS Color 4's `(max - l) / min(l, 1 - l)`, which
    # is `delta / (max + min)` below a lightness of 0.5 and
    # `delta / (2 - max - min)` above it, and is 0 at a lightness of 0
    # or 1, where both would divide by zero for an out-of-gamut color.
    {h, s} =
      if delta == 0 do
        {0.0, 0.0}
      else
        {hue(max, r, g, b, delta), saturation(max, l)}
      end

    {:ok, %__MODULE__{h: h, s: s, l: l, alpha: alpha}}
  end

  def from_srgb(other) do
    Color.Validation.invalid(other, Color.SRGB)
  end

  defp saturation(_max, l) when l == 0 or l == 1 do
    0.0
  end

  defp saturation(max, l) do
    (max - l) / min(l, 1 - l)
  end

  @doc """
  Converts an HSL color to CIE `XYZ` via sRGB.

  ### Arguments

  * `hsl` is a `Color.HSL` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}`.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.HSL.to_xyz(%Color.HSL{h: 0.0, s: 1.0, l: 0.5})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.4125, 0.2127, 0.0193}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{} = hsl)
      when is_channel(hsl.h) and is_channel(hsl.s) and is_channel(hsl.l) and is_alpha(hsl.alpha) do
    with {:ok, srgb} <- to_srgb(hsl), do: Color.SRGB.to_xyz(srgb)
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color to HSL via sRGB.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.HSL{}}`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, xyz} = Color.SRGB.to_xyz(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0})
      iex> {:ok, hsl} = Color.HSL.from_xyz(xyz)
      iex> {Float.round(hsl.h, 4), Float.round(hsl.s, 4), Float.round(hsl.l, 4)}
      {0.0, 1.0, 0.5}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{} = xyz) when is_valid_xyz(xyz) do
    with {:ok, srgb} <- Color.SRGB.from_xyz(xyz), do: from_srgb(srgb)
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end

  defp hue(max, r, g, b, delta) do
    h =
      cond do
        max == r ->
          (g - b) / delta +
            if g < b do
              6
            else
              0
            end

        max == g ->
          (b - r) / delta + 2

        true ->
          (r - g) / delta + 4
      end

    h / 6
  end

  defp hue_to_rgb(v1, v2, vh) do
    vh =
      cond do
        vh < 0 -> vh + 1
        vh > 1 -> vh - 1
        true -> vh
      end

    cond do
      6 * vh < 1 -> v1 + (v2 - v1) * 6 * vh
      2 * vh < 1 -> v2
      3 * vh < 2 -> v1 + (v2 - v1) * (2 / 3 - vh) * 6
      true -> v1
    end
  end
end
