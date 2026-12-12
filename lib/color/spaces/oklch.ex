defmodule Color.Oklch do
  @moduledoc """
  Cylindrical representation of Oklab: lightness, chroma, hue.

  Hue `h` is expressed in degrees in `[0, 360)`.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Oklab, as: Math

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:l, :c, :h, :alpha]

  @typedoc """
  Cylindrical Oklab. `l` is lightness in `[0.0, 1.0]`, `c` is chroma
  `≥ 0`, and `h` is hue in degrees `[0.0, 360.0)`. Defined against D65.
  """
  @type t :: %__MODULE__{
          l: float() | nil,
          c: float() | nil,
          h: float() | nil,
          alpha: Color.Types.alpha()
        }

  @doc """
  Converts an Oklch color to Oklab.

  ### Arguments

  * `oklch` is a `Color.Oklch` struct.

  ### Returns

  * `{:ok, %Color.Oklab{}}`.

  * `{:error, exception}` when `oklch` is not a `Color.Oklch` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, oklab} = Color.Oklch.to_oklab(%Color.Oklch{l: 0.5, c: 0.0, h: 0.0})
      iex> {oklab.l, oklab.a, oklab.b}
      {0.5, 0.0, 0.0}

  """
  @spec to_oklab(t()) :: {:ok, Color.Oklab.t()} | {:error, Exception.t()}
  def to_oklab(%__MODULE__{l: l, c: c, h: h, alpha: alpha})
      when is_channel(l) and is_channel(c) and is_channel(h) and is_alpha(alpha) do
    {l2, a, b} = Math.oklch_to_oklab({l, c, h})
    {:ok, %Color.Oklab{l: l2, a: a, b: b, alpha: alpha}}
  end

  def to_oklab(other) do
    Color.Validation.invalid(other, __MODULE__)
  end

  @doc """
  Converts an Oklab color to Oklch.

  ### Arguments

  * `oklab` is a `Color.Oklab` struct.

  ### Returns

  * `{:ok, %Color.Oklch{}}`.

  * `{:error, exception}` when `oklab` is not a `Color.Oklab` struct, or
    has a channel that is not a number in `[-1.0e15, 1.0e15]` or an
    alpha outside `[0, 1]`.

  ### Example

      iex> {:ok, oklch} = Color.Oklch.from_oklab(%Color.Oklab{l: 0.5, a: 0.0, b: 0.0})
      iex> {oklch.l, oklch.c, oklch.h}
      {0.5, 0.0, 0.0}

  """
  @spec from_oklab(Color.Oklab.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_oklab(%Color.Oklab{l: l, a: a, b: b, alpha: alpha})
      when is_channel(l) and is_channel(a) and is_channel(b) and is_alpha(alpha) do
    {l2, c, h} = Math.oklab_to_oklch({l, a, b})
    {:ok, %__MODULE__{l: l2, c: c, h: h, alpha: alpha}}
  end

  def from_oklab(other) do
    Color.Validation.invalid(other, Color.Oklab)
  end

  @doc """
  Converts an Oklch color to CIE `XYZ` (D65/2°) via Oklab.

  ### Arguments

  * `oklch` is a `Color.Oklch` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}`.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.Oklch.to_xyz(%Color.Oklch{l: 1.0, c: 0.0, h: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{} = oklch)
      when is_channel(oklch.l) and is_channel(oklch.c) and is_channel(oklch.h) and
             is_alpha(oklch.alpha) do
    with {:ok, oklab} <- to_oklab(oklch), do: Color.Oklab.to_xyz(oklab)
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color (D65/2°) to Oklch via Oklab.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.Oklch{}}`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> xyz = %Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2}
      iex> {:ok, oklch} = Color.Oklch.from_xyz(xyz)
      iex> {Float.round(oklch.l, 3), Float.round(oklch.c, 3)}
      {1.0, 0.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{} = xyz) when is_valid_xyz(xyz) do
    with {:ok, oklab} <- Color.Oklab.from_xyz(xyz), do: from_oklab(oklab)
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
