defmodule Color.RGB do
  @moduledoc """
  Linear (un-companded) RGB relative to a named working space.

  See `Color.SRGB` for the companded sRGB working-space color type.
  This module covers every RGB working space listed in
  `Color.RGB.WorkingSpace`: `:SRGB`, `:Adobe`, `:ProPhoto`, `:Rec709`,
  `:Rec2020` etc. Channels are unit floats.

  The working-space conversion matrices are computed at compile time
  by `Color.RGB.WorkingSpace`, so a conversion only looks them up.

  """

  alias Color.Conversion.Lindbloom

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:r, :g, :b, :alpha, :working_space]

  @typedoc """
  Linear RGB in any named working space. The `working_space` field
  identifies which set of primaries and reference white to use; see
  `Color.RGB.WorkingSpace.rgb_working_spaces/0` for the full list.
  """
  @type t :: %__MODULE__{
          r: float() | nil,
          g: float() | nil,
          b: float() | nil,
          alpha: Color.Types.alpha(),
          working_space: Color.Types.working_space() | nil
        }

  @doc """
  Converts a linear RGB color to CIE `XYZ`.

  ### Arguments

  * `rgb` is a `Color.RGB` struct whose `:working_space` names an RGB
    working space (for example `:SRGB`, `:Adobe`, `:ProPhoto`).

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged with the working space's illuminant
    and 2° observer angle, or

  * `{:error, %Color.UnknownWorkingSpaceError{}}` when the working
    space is unknown.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.RGB.to_xyz(%Color.RGB{r: 1.0, g: 1.0, b: 1.0, working_space: :SRGB})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4)}
      {0.9505, 1.0}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{r: r, g: g, b: b, alpha: alpha, working_space: space} = color)
      when is_channel(color.r) and is_channel(color.g) and is_channel(color.b) and
             is_alpha(color.alpha) do
    with {:ok, info} <- Color.RGB.WorkingSpace.rgb_conversion_matrix(space) do
      {x, y, z} = Lindbloom.rgb_to_xyz({r, g, b}, info.to_xyz)

      {:ok,
       %Color.XYZ{
         x: x,
         y: y,
         z: z,
         alpha: alpha,
         illuminant: info.illuminant,
         observer_angle: info.observer_angle
       }}
    end
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  @doc """
  Converts a CIE `XYZ` color to linear RGB in the given working space.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct. Its illuminant must match the working
    space — if not, chromatically adapt first.

  * `working_space` is an atom naming the target RGB working space.

  ### Returns

  * `{:ok, %Color.RGB{}}`, or

  * `{:error, %Color.UnknownWorkingSpaceError{}}` when the working
    space is unknown.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> xyz = %Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2}
      iex> {:ok, rgb} = Color.RGB.from_xyz(xyz, :SRGB)
      iex> {Float.round(rgb.r, 3), Float.round(rgb.g, 3), Float.round(rgb.b, 3)}
      {1.0, 1.0, 1.0}

  """
  @spec from_xyz(Color.XYZ.t(), Color.Types.working_space()) ::
          {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz, working_space)
      when is_valid_xyz(xyz) do
    with {:ok, info} <- Color.RGB.WorkingSpace.rgb_conversion_matrix(working_space) do
      {r, g, b} = Lindbloom.xyz_to_rgb({x, y, z}, info.from_xyz)

      {:ok, %__MODULE__{r: r, g: g, b: b, alpha: alpha, working_space: working_space}}
    end
  end

  def from_xyz(other, _working_space) do
    Color.Validation.invalid_xyz(other)
  end
end
