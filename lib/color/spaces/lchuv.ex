defmodule Color.LCHuv do
  @moduledoc """
  Cylindrical representation of CIE `L*u*v*`: lightness, chroma, hue.

  The `h` hue is expressed in degrees in `[0, 360)`.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Lindbloom

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:l, :c, :h, :alpha, illuminant: :D65, observer_angle: 2]

  @type t :: %__MODULE__{
          l: number() | nil,
          c: number() | nil,
          h: number() | nil,
          alpha: number() | nil,
          illuminant: atom(),
          observer_angle: 2 | 10
        }

  @doc """
  Converts an `LCHuv` color to `L*u*v*`.

  ### Arguments

  * `lch` is a `Color.LCHuv` struct.

  ### Returns

  * `{:ok, %Color.Luv{}}`.

  * `{:error, exception}` when `lch` is not a `Color.LCHuv` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, luv} = Color.LCHuv.to_luv(%Color.LCHuv{l: 50.0, c: 0.0, h: 0.0})
      iex> {luv.l, luv.u, luv.v}
      {50.0, 0.0, 0.0}

  """
  @spec to_luv(t()) :: {:ok, Color.Luv.t()} | {:error, Exception.t()}
  def to_luv(%__MODULE__{l: l, c: c, h: h, alpha: alpha} = lch)
      when is_channel(l) and is_channel(c) and is_channel(h) and is_alpha(alpha) do
    {l2, u, v} = Lindbloom.lchuv_to_luv({l, c, h})

    {:ok,
     %Color.Luv{
       l: l2,
       u: u,
       v: v,
       alpha: alpha,
       illuminant: lch.illuminant,
       observer_angle: lch.observer_angle
     }}
  end

  def to_luv(other) do
    Color.Validation.invalid(other, __MODULE__)
  end

  @doc """
  Converts an `L*u*v*` color to `LCHuv`.

  ### Arguments

  * `luv` is a `Color.Luv` struct.

  ### Returns

  * `{:ok, %Color.LCHuv{}}`.

  * `{:error, exception}` when `luv` is not a `Color.Luv` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> luv = %Color.Luv{l: 50.0, u: 0.0, v: 0.0}
      iex> {:ok, lch} = Color.LCHuv.from_luv(luv)
      iex> {lch.l, lch.c, lch.h}
      {50.0, 0.0, 0.0}

  """
  @spec from_luv(Color.Luv.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_luv(%Color.Luv{l: l, u: u, v: v, alpha: alpha} = luv)
      when is_channel(l) and is_channel(u) and is_channel(v) and is_alpha(alpha) do
    {l2, c, h} = Lindbloom.luv_to_lchuv({l, u, v})

    {:ok,
     %__MODULE__{
       l: l2,
       c: c,
       h: h,
       alpha: alpha,
       illuminant: luv.illuminant,
       observer_angle: luv.observer_angle
     }}
  end

  def from_luv(other) do
    Color.Validation.invalid(other, Color.Luv)
  end

  @doc """
  Converts an `LCHuv` color to CIE `XYZ` via `L*u*v*`.

  ### Arguments

  * `lch` is a `Color.LCHuv` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}`, or

  * `{:error, exception}` when the color's illuminant or observer angle
    is unknown.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.LCHuv.to_xyz(%Color.LCHuv{l: 53.237, c: 179.04, h: 12.177})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.4124, 0.2126, 0.0193}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{} = lch)
      when is_channel(lch.l) and is_channel(lch.c) and is_channel(lch.h) and is_alpha(lch.alpha) do
    with {:ok, luv} <- to_luv(lch) do
      Color.Luv.to_xyz(luv)
    end
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color to `LCHuv` via `L*u*v*`.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.LCHuv{}}`, or

  * `{:error, exception}` when the XYZ color's illuminant or observer
    angle is unknown.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, lch} = Color.LCHuv.from_xyz(%Color.XYZ{x: 0.4124, y: 0.2126, z: 0.0193, illuminant: :D65, observer_angle: 2})
      iex> {Float.round(lch.l, 1), Float.round(lch.c, 1), Float.round(lch.h, 1)}
      {53.2, 179.1, 12.2}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{} = xyz) when is_valid_xyz(xyz) do
    with {:ok, luv} <- Color.Luv.from_xyz(xyz) do
      from_luv(luv)
    end
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
