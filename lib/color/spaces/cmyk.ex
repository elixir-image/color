defmodule Color.CMYK do
  @moduledoc """
  Device CMYK color space. This is the simple "subtractive from sRGB"
  device CMYK — it does NOT use an ICC profile, so it is not suitable
  for color-accurate print workflows. For that, pass the sRGB (or
  AdobeRGB) struct through a real CMS.

  All channels are unit floats in `[0, 1]`.

  """

  @behaviour Color.Behaviour

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:c, :m, :y, :k, :alpha]

  @typedoc """
  A simple subtractive CMYK colour. Each of `c`, `m`, `y`, `k` is a
  unit float in `[0.0, 1.0]`. No ICC profile is implied — this is
  device-independent CMYK suitable for `device-cmyk()` interchange,
  not for press output.
  """
  @type t :: %__MODULE__{
          c: float() | nil,
          m: float() | nil,
          y: float() | nil,
          k: float() | nil,
          alpha: Color.Types.alpha()
        }

  @doc """
  Converts a CMYK color to sRGB.

  ### Arguments

  * `cmyk` is a `Color.CMYK` struct.

  ### Returns

  * `{:ok, %Color.SRGB{}}`.

  * `{:error, exception}` when `cmyk` is not a `Color.CMYK` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Examples

      iex> {:ok, srgb} = Color.CMYK.to_srgb(%Color.CMYK{c: 0.0, m: 0.0, y: 0.0, k: 0.0})
      iex> {srgb.r, srgb.g, srgb.b}
      {1.0, 1.0, 1.0}

      iex> {:ok, srgb} = Color.CMYK.to_srgb(%Color.CMYK{c: 1.0, m: 1.0, y: 0.0, k: 0.0})
      iex> {srgb.r, srgb.g, srgb.b}
      {0.0, 0.0, 1.0}

  """
  @spec to_srgb(t()) :: {:ok, Color.SRGB.t()} | {:error, Exception.t()}
  def to_srgb(%__MODULE__{c: c, m: m, y: y, k: k, alpha: alpha})
      when is_channel(c) and is_channel(m) and is_channel(y) and is_channel(k) and is_alpha(alpha) do
    r = (1 - c) * (1 - k)
    g = (1 - m) * (1 - k)
    b = (1 - y) * (1 - k)
    {:ok, %Color.SRGB{r: r, g: g, b: b, alpha: alpha}}
  end

  def to_srgb(other) do
    Color.Validation.invalid(other, __MODULE__)
  end

  @doc """
  Converts an sRGB color to CMYK.

  ### Arguments

  * `srgb` is a `Color.SRGB` struct.

  ### Returns

  * `{:ok, %Color.CMYK{}}`.

  * `{:error, exception}` when `srgb` is not a `Color.SRGB` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, cmyk} = Color.CMYK.from_srgb(%Color.SRGB{r: 0.0, g: 0.0, b: 1.0})
      iex> {cmyk.c, cmyk.m, cmyk.y, cmyk.k}
      {1.0, 1.0, 0.0, 0.0}

  """
  @spec from_srgb(Color.SRGB.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_srgb(%Color.SRGB{r: r, g: g, b: b, alpha: alpha})
      when is_channel(r) and is_channel(g) and is_channel(b) and is_alpha(alpha) do
    k = 1 - max(max(r, g), b)

    {c, m, y} =
      if k == 1.0 do
        {0.0, 0.0, 0.0}
      else
        {(1 - r - k) / (1 - k), (1 - g - k) / (1 - k), (1 - b - k) / (1 - k)}
      end

    {:ok, %__MODULE__{c: c, m: m, y: y, k: k, alpha: alpha}}
  end

  def from_srgb(other) do
    Color.Validation.invalid(other, Color.SRGB)
  end

  @doc """
  Converts a CMYK color to CIE `XYZ` via sRGB.

  ### Arguments

  * `cmyk` is a `Color.CMYK` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged D65/2°, by way of `Color.SRGB`.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.CMYK.to_xyz(%Color.CMYK{c: 0.0, m: 1.0, y: 1.0, k: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.4125, 0.2127, 0.0193}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{} = cmyk)
      when is_channel(cmyk.c) and is_channel(cmyk.m) and is_channel(cmyk.y) and is_channel(cmyk.k) and
             is_alpha(cmyk.alpha) do
    with {:ok, srgb} <- to_srgb(cmyk), do: Color.SRGB.to_xyz(srgb)
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color to CMYK via sRGB.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.CMYK{}}`, by way of `Color.SRGB`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, xyz} = Color.SRGB.to_xyz(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0})
      iex> {:ok, cmyk} = Color.CMYK.from_xyz(xyz)
      iex> {Float.round(cmyk.c, 4), Float.round(cmyk.m, 4), Float.round(cmyk.y, 4), Float.round(cmyk.k, 4)}
      {0.0, 1.0, 1.0, 0.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{} = xyz) when is_valid_xyz(xyz) do
    with {:ok, srgb} <- Color.SRGB.from_xyz(xyz), do: from_srgb(srgb)
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
