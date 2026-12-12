defmodule Color.LCHab do
  @moduledoc """
  Cylindrical representation of CIE `L*a*b*`: lightness, chroma, hue.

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
  Converts an `LCHab` color to `L*a*b*`.

  ### Arguments

  * `lch` is a `Color.LCHab` struct.

  ### Returns

  * `{:ok, %Color.Lab{}}`.

  * `{:error, exception}` when `lch` is not a `Color.LCHab` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, lab} = Color.LCHab.to_lab(%Color.LCHab{l: 50.0, c: 0.0, h: 0.0})
      iex> {lab.l, lab.a, lab.b}
      {50.0, 0.0, 0.0}

  """
  @spec to_lab(t()) :: {:ok, Color.Lab.t()} | {:error, Exception.t()}
  def to_lab(%__MODULE__{l: l, c: c, h: h, alpha: alpha} = lch)
      when is_channel(l) and is_channel(c) and is_channel(h) and is_alpha(alpha) do
    {l2, a, b} = Lindbloom.lchab_to_lab({l, c, h})

    {:ok,
     %Color.Lab{
       l: l2,
       a: a,
       b: b,
       alpha: alpha,
       illuminant: lch.illuminant,
       observer_angle: lch.observer_angle
     }}
  end

  def to_lab(other) do
    Color.Validation.invalid(other, __MODULE__)
  end

  @doc """
  Converts an `L*a*b*` color to `LCHab`.

  ### Arguments

  * `lab` is a `Color.Lab` struct.

  ### Returns

  * `{:ok, %Color.LCHab{}}`.

  * `{:error, exception}` when `lab` is not a `Color.Lab` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> lab = %Color.Lab{l: 50.0, a: 0.0, b: 0.0}
      iex> {:ok, lch} = Color.LCHab.from_lab(lab)
      iex> {lch.l, lch.c, lch.h}
      {50.0, 0.0, 0.0}

  """
  @spec from_lab(Color.Lab.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_lab(%Color.Lab{l: l, a: a, b: b, alpha: alpha} = lab)
      when is_channel(l) and is_channel(a) and is_channel(b) and is_alpha(alpha) do
    {l2, c, h} = Lindbloom.lab_to_lchab({l, a, b})

    {:ok,
     %__MODULE__{
       l: l2,
       c: c,
       h: h,
       alpha: alpha,
       illuminant: lab.illuminant,
       observer_angle: lab.observer_angle
     }}
  end

  def from_lab(other) do
    Color.Validation.invalid(other, Color.Lab)
  end

  @doc """
  Converts an `LCHab` color to CIE `XYZ` via `L*a*b*`.

  ### Arguments

  * `lch` is a `Color.LCHab` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}`, or

  * `{:error, exception}` when the color's illuminant or observer angle
    is unknown.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.LCHab.to_xyz(%Color.LCHab{l: 100.0, c: 0.0, h: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{} = lch)
      when is_channel(lch.l) and is_channel(lch.c) and is_channel(lch.h) and is_alpha(lch.alpha) do
    with {:ok, lab} <- to_lab(lch) do
      Color.Lab.to_xyz(lab)
    end
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color to `LCHab` via `L*a*b*`.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.LCHab{}}`, or

  * `{:error, exception}` when the XYZ color's illuminant or observer
    angle is unknown.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> xyz = %Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2}
      iex> {:ok, lch} = Color.LCHab.from_xyz(xyz)
      iex> {Float.round(lch.l, 2), Float.round(lch.c, 5)}
      {100.0, 0.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{} = xyz) when is_valid_xyz(xyz) do
    with {:ok, lab} <- Color.Lab.from_xyz(xyz) do
      from_lab(lab)
    end
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
