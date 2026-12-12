defmodule Color.AdobeRGB do
  @moduledoc """
  Adobe RGB (1998) color space, using the Lindbloom Adobe working space
  (primaries from Adobe RGB (1998) specification, D65 reference white)
  and simple gamma companding with `γ = 2.19921875`.

  Channels `r`, `g`, `b` are unit floats in `[0, 1]`.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Lindbloom

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:r, :g, :b, :alpha]

  @type t :: %__MODULE__{
          r: number() | nil,
          g: number() | nil,
          b: number() | nil,
          alpha: number() | nil
        }

  @gamma 2.19921875

  {:ok, info} = Color.RGB.WorkingSpace.rgb_conversion_matrix(:Adobe)
  @to_xyz_matrix info.to_xyz
  @from_xyz_matrix info.from_xyz
  @illuminant info.illuminant
  @observer_angle info.observer_angle

  @doc """
  Converts an Adobe RGB color to a CIE `XYZ` color.

  ### Arguments

  * `adobe` is a `Color.AdobeRGB` struct with unit-range channels.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged with D65/2°, `Y ∈ [0, 1]`.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.AdobeRGB.to_xyz(%Color.AdobeRGB{r: 1.0, g: 1.0, b: 1.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{r: r, g: g, b: b, alpha: alpha} = color)
      when is_channel(color.r) and is_channel(color.g) and is_channel(color.b) and
             is_alpha(color.alpha) do
    linear = {
      Lindbloom.gamma_inverse_compand(r, @gamma),
      Lindbloom.gamma_inverse_compand(g, @gamma),
      Lindbloom.gamma_inverse_compand(b, @gamma)
    }

    {x, y, z} = Lindbloom.rgb_to_xyz(linear, @to_xyz_matrix)

    {:ok,
     %Color.XYZ{
       x: x,
       y: y,
       z: z,
       alpha: alpha,
       illuminant: @illuminant,
       observer_angle: @observer_angle
     }}
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color (assumed D65/2°) to Adobe RGB.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.AdobeRGB{}}`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> xyz = %Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2}
      iex> {:ok, adobe} = Color.AdobeRGB.from_xyz(xyz)
      iex> {Float.round(adobe.r, 3), Float.round(adobe.g, 3), Float.round(adobe.b, 3)}
      {1.0, 1.0, 1.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz) when is_valid_xyz(xyz) do
    {lr, lg, lb} = Lindbloom.xyz_to_rgb({x, y, z}, @from_xyz_matrix)

    {:ok,
     %__MODULE__{
       r: Lindbloom.gamma_compand(lr, @gamma),
       g: Lindbloom.gamma_compand(lg, @gamma),
       b: Lindbloom.gamma_compand(lb, @gamma),
       alpha: alpha
     }}
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
