defmodule Color.HPLuv do
  @moduledoc """
  HPLuv — the "pastel" sibling of HSLuv.

  Where HSLuv lets `S = 100` reach the full sRGB gamut boundary (which
  gives different chromas at different hues), HPLuv rescales so that
  `S = 100` is the largest chroma achievable at the given `L` at ALL
  hues. This means HPLuv cannot represent the most saturated sRGB
  colours at any given lightness, but any `HPLuv(h, 100, l)` triple is
  achromatically consistent across hues — useful for "pastel" palettes.

  Reference: https://www.hsluv.org/ (Alexei Boronine).

  """

  @behaviour Color.Behaviour

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:h, :s, :l, :alpha]

  @typedoc """
  An HPLuv colour. Like HSLuv but with the chroma component clipped
  to the largest pastel-friendly chroma at the given lightness.
  Hue in degrees `[0.0, 360.0)`, saturation and lightness as
  percentages `[0.0, 100.0]`.
  """
  @type t :: %__MODULE__{
          h: float() | nil,
          s: float() | nil,
          l: float() | nil,
          alpha: Color.Types.alpha()
        }

  @doc """
  Converts an HPLuv color to `LCHuv`.

  ### Arguments

  * `hpluv` is a `Color.HPLuv` struct.

  ### Returns

  * `{:ok, %Color.LCHuv{}}`.

  * `{:error, exception}` when `hpluv` is not a `Color.HPLuv` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, lch} = Color.HPLuv.to_lchuv(%Color.HPLuv{h: 0.0, s: 0.0, l: 50.0})
      iex> {Float.round(lch.l, 2), Float.round(lch.c, 2)}
      {50.0, 0.0}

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
        mx = Color.HSLuv.Gamut.max_safe_chroma_for_l(l)
        c = mx * s / 100
        {:ok, %Color.LCHuv{l: l, c: c, h: h, alpha: alpha}}
    end
  end

  def to_lchuv(other) do
    Color.Validation.invalid(other, __MODULE__)
  end

  @doc """
  Converts an `LCHuv` color to HPLuv.

  ### Arguments

  * `lchuv` is a `Color.LCHuv` struct.

  ### Returns

  * `{:ok, %Color.HPLuv{}}`. Pure white and black have zero saturation.

  * `{:error, exception}` when `lchuv` is not a `Color.LCHuv` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, hpluv} = Color.HPLuv.from_lchuv(%Color.LCHuv{l: 50.0, c: 10.0, h: 120.0})
      iex> {Float.round(hpluv.h, 1), Float.round(hpluv.s, 1), Float.round(hpluv.l, 1)}
      {120.0, 25.4, 50.0}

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
        mx = Color.HSLuv.Gamut.max_safe_chroma_for_l(l)
        s = c / mx * 100
        {:ok, %__MODULE__{h: h, s: s, l: l, alpha: alpha}}
    end
  end

  def from_lchuv(other) do
    Color.Validation.invalid(other, Color.LCHuv)
  end

  @doc """
  Converts an HPLuv color to CIE `XYZ` via `LCHuv`.

  ### Arguments

  * `hpluv` is a `Color.HPLuv` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged D65/2°, by way of `Color.LCHuv`, or

  * `{:error, exception}` when the conversion through `Color.LCHuv`
    fails.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.HPLuv.to_xyz(%Color.HPLuv{h: 12.177, s: 100.0, l: 53.237})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.2557, 0.2126, 0.1775}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{} = hpluv)
      when is_channel(hpluv.h) and is_channel(hpluv.s) and is_channel(hpluv.l) and
             is_alpha(hpluv.alpha) do
    with {:ok, lch} <- to_lchuv(hpluv), do: Color.LCHuv.to_xyz(lch)
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color to HPLuv via `LCHuv`.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.HPLuv{}}`, by way of `Color.LCHuv`. Saturation exceeds
    100 for colors outside the pastel range HPLuv covers, or

  * `{:error, exception}` when the XYZ color's illuminant or observer
    angle is unknown.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, hpluv} = Color.HPLuv.from_xyz(%Color.XYZ{x: 0.4124, y: 0.2126, z: 0.0193, illuminant: :D65, observer_angle: 2})
      iex> {Float.round(hpluv.h, 1), Float.round(hpluv.l, 1)}
      {12.2, 53.2}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{} = xyz) when is_valid_xyz(xyz) do
    with {:ok, lch} <- Color.LCHuv.from_xyz(xyz), do: from_lchuv(lch)
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
