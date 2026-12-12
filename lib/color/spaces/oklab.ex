defmodule Color.Oklab do
  @moduledoc """
  Oklab perceptual color space (Björn Ottosson, 2020).

  Oklab is defined relative to CIE XYZ under the D65 reference white
  with `Y ∈ [0, 1]`. Conversions here assume the input `Color.XYZ` is
  already D65; if it is tagged with a different illuminant you should
  chromatically adapt it first with `Color.ChromaticAdaptation`.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Oklab, as: Math

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:l, :a, :b, :alpha]

  @type t :: %__MODULE__{
          l: number() | nil,
          a: number() | nil,
          b: number() | nil,
          alpha: number() | nil
        }

  @doc """
  Converts an Oklab color to a CIE `XYZ` color (D65/2°).

  ### Arguments

  * `oklab` is a `Color.Oklab` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged D65/2°.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.Oklab.to_xyz(%Color.Oklab{l: 1.0, a: 0.0, b: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{l: l, a: a, b: b, alpha: alpha} = color)
      when is_channel(color.l) and is_channel(color.a) and is_channel(color.b) and
             is_alpha(color.alpha) do
    {x, y, z} = Math.oklab_to_xyz({l, a, b})

    {:ok,
     %Color.XYZ{
       x: x,
       y: y,
       z: z,
       alpha: alpha,
       illuminant: :D65,
       observer_angle: 2
     }}
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color (D65/2°) to Oklab.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct. Its illuminant should be `:D65`;
    if not, adapt first with `Color.ChromaticAdaptation`.

  ### Returns

  * `{:ok, %Color.Oklab{}}`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> xyz = %Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2}
      iex> {:ok, oklab} = Color.Oklab.from_xyz(xyz)
      iex> {Float.round(oklab.l, 3), abs(oklab.a) < 1.0e-4, abs(oklab.b) < 1.0e-4}
      {1.0, true, true}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz) when is_valid_xyz(xyz) do
    {l, a, b} = Math.xyz_to_oklab({x, y, z})
    {:ok, %__MODULE__{l: l, a: a, b: b, alpha: alpha}}
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
