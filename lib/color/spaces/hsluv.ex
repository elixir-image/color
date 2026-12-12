defmodule Color.HSLuv do
  @moduledoc """
  HSLuv — a perceptually-uniform alternative to HSL, built on CIELUV.

  Reference: https://www.hsluv.org/ (Alexei Boronine, 2015).

  HSLuv is a cylindrical reparameterisation of `LCHuv` where `S` is
  rescaled so `S = 100` is always the maximum chroma achievable inside
  the sRGB gamut for the given `L` and `H`. Equal steps in `S` therefore
  produce perceptually similar saturation steps across the hue circle,
  unlike plain HSL where equal steps in `S` mean wildly different
  perceptual saturation for different hues.

  Channels:

  * `h ∈ [0, 360)` — hue in degrees.

  * `s ∈ [0, 100]` — saturation (0 = gray, 100 = sRGB gamut edge).

  * `l ∈ [0, 100]` — lightness.

  """

  @behaviour Color.Behaviour

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:h, :s, :l, :alpha]

  @typedoc """
  An HSLuv colour (Boronine 2015). Hue in degrees `[0.0, 360.0)`,
  saturation and lightness as percentages `[0.0, 100.0]`. Built on
  CIELUV, perceptually uniform.
  """
  @type t :: %__MODULE__{
          h: float() | nil,
          s: float() | nil,
          l: float() | nil,
          alpha: Color.Types.alpha()
        }

  @doc """
  Converts an HSLuv color to `LCHuv`.

  ### Arguments

  * `hsluv` is a `Color.HSLuv` struct.

  ### Returns

  * `{:ok, %Color.LCHuv{}}` (D65/2°).

  * `{:error, exception}` when `hsluv` is not a `Color.HSLuv` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, lch} = Color.HSLuv.to_lchuv(%Color.HSLuv{h: 12.177, s: 100.0, l: 53.237})
      iex> {Float.round(lch.l, 2), Float.round(lch.c, 2), Float.round(lch.h, 2)}
      {53.24, 179.04, 12.18}

  """
  @spec to_lchuv(t()) :: {:ok, Color.LCHuv.t()} | {:error, Exception.t()}
  def to_lchuv(%__MODULE__{h: h, s: s, l: l, alpha: alpha})
      when is_channel(h) and is_channel(s) and is_channel(l) and is_alpha(alpha) do
    cond do
      l > 100 - 1.0e-7 ->
        {:ok, %Color.LCHuv{l: 100.0, c: 0.0, h: h, alpha: alpha}}

      l < 1.0e-8 ->
        {:ok, %Color.LCHuv{l: 0.0, c: 0.0, h: h, alpha: alpha}}

      true ->
        mx = Color.HSLuv.Gamut.max_chroma_for_lh(l, h)
        c = mx * s / 100
        {:ok, %Color.LCHuv{l: l, c: c, h: h, alpha: alpha}}
    end
  end

  def to_lchuv(other) do
    Color.Validation.invalid(other, __MODULE__)
  end

  @doc """
  Converts an `LCHuv` color to HSLuv.

  ### Arguments

  * `lchuv` is a `Color.LCHuv` struct.

  ### Returns

  * `{:ok, %Color.HSLuv{}}`.

  * `{:error, exception}` when `lchuv` is not a `Color.LCHuv` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, hsluv} = Color.HSLuv.from_lchuv(%Color.LCHuv{l: 53.237, c: 179.04, h: 12.177})
      iex> {Float.round(hsluv.h, 1), Float.round(hsluv.s, 1), Float.round(hsluv.l, 1)}
      {12.2, 100.0, 53.2}

  """
  @spec from_lchuv(Color.LCHuv.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_lchuv(%Color.LCHuv{l: l, c: c, h: h, alpha: alpha})
      when is_channel(l) and is_channel(c) and is_channel(h) and is_alpha(alpha) do
    cond do
      l > 100 - 1.0e-7 ->
        {:ok, %__MODULE__{h: h, s: 0.0, l: 100.0, alpha: alpha}}

      l < 1.0e-8 ->
        {:ok, %__MODULE__{h: h, s: 0.0, l: 0.0, alpha: alpha}}

      true ->
        mx = Color.HSLuv.Gamut.max_chroma_for_lh(l, h)
        s = c / mx * 100
        {:ok, %__MODULE__{h: h, s: s, l: l, alpha: alpha}}
    end
  end

  def from_lchuv(other) do
    Color.Validation.invalid(other, Color.LCHuv)
  end

  @doc """
  Converts an HSLuv color to CIE `XYZ` via `LCHuv`.

  ### Arguments

  * `hsluv` is a `Color.HSLuv` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged D65/2°, by way of `Color.LCHuv`, or

  * `{:error, exception}` when the conversion through `Color.LCHuv`
    fails.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.HSLuv.to_xyz(%Color.HSLuv{h: 12.177, s: 100.0, l: 53.237})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.4124, 0.2126, 0.0193}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{} = hsluv)
      when is_channel(hsluv.h) and is_channel(hsluv.s) and is_channel(hsluv.l) and
             is_alpha(hsluv.alpha) do
    with {:ok, lch} <- to_lchuv(hsluv), do: Color.LCHuv.to_xyz(lch)
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color to HSLuv via `LCHuv`.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.HSLuv{}}`, by way of `Color.LCHuv`, or

  * `{:error, exception}` when the XYZ color's illuminant or observer
    angle is unknown.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, hsluv} = Color.HSLuv.from_xyz(%Color.XYZ{x: 0.4124, y: 0.2126, z: 0.0193, illuminant: :D65, observer_angle: 2})
      iex> {Float.round(hsluv.h, 1), Float.round(hsluv.s, 1), Float.round(hsluv.l, 1)}
      {12.2, 100.0, 53.2}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{} = xyz) when is_valid_xyz(xyz) do
    with {:ok, lch} <- Color.LCHuv.from_xyz(xyz), do: from_lchuv(lch)
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
