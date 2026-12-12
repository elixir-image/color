defmodule Color.Luv do
  @moduledoc """
  CIE 1976 `L*u*v*` color space.

  Conversions use the Lindbloom formulas with exact CIE constants
  `ε = 216/24389` and `κ = 24389/27`.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Lindbloom
  alias Color.Tristimulus

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:l, :u, :v, :alpha, illuminant: :D65, observer_angle: 2]

  @type t :: %__MODULE__{
          l: number() | nil,
          u: number() | nil,
          v: number() | nil,
          alpha: number() | nil,
          illuminant: atom(),
          observer_angle: 2 | 10
        }

  @doc """
  Converts an `L*u*v*` color to a CIE `XYZ` color.

  ### Arguments

  * `luv` is a `Color.Luv` struct.

  * `options` is a keyword list.

  ### Options

  * `:illuminant` overrides the reference-white illuminant from the
    `luv` struct. Defaults to `luv.illuminant`.

  * `:observer_angle` overrides the observer angle. Defaults to
    `luv.observer_angle`.

  ### Returns

  * `{:ok, %Color.XYZ{}}`, or

  * `{:error, %Color.UnknownIlluminantError{}}` when the reference
    white's illuminant is unknown, or

  * `{:error, %Color.InvalidArgumentError{}}` when its observer angle
    is not `2` or `10`.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter, or

  * `{:error, %Color.InvalidColorError{}}` when the lightness is not
    zero and v' is zero, which has no XYZ.

  ### Example

      iex> {:ok, xyz} = Color.Luv.to_xyz(%Color.Luv{l: 100.0, u: 0.0, v: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec to_xyz(t(), keyword()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(color, options \\ [])

  def to_xyz(%__MODULE__{l: l, u: u, v: v, alpha: alpha} = luv, options)
      when is_channel(luv.l) and is_channel(luv.u) and is_channel(luv.v) and is_alpha(luv.alpha) do
    with :ok <- Color.Options.check_keys(options, [:illuminant, :observer_angle]),
         illuminant = Keyword.get(options, :illuminant, luv.illuminant),
         observer_angle = Keyword.get(options, :observer_angle, luv.observer_angle),
         {:ok, [xr, yr, zr]} <- Tristimulus.tristimulus(illuminant, observer_angle),
         :ok <- check_decodable(luv, {xr, yr, zr}) do
      {x, y, z} = Lindbloom.luv_to_xyz({l, u, v}, {xr, yr, zr})

      {:ok,
       %Color.XYZ{
         x: x,
         y: y,
         z: z,
         alpha: alpha,
         illuminant: illuminant,
         observer_angle: observer_angle
       }}
    end
  end

  def to_xyz(color, _options) do
    Color.Validation.invalid(color, __MODULE__)
  end

  defp check_decodable(%__MODULE__{l: l, u: u, v: v} = luv, white) do
    if Lindbloom.luv_decodable?({l, u, v}, white) do
      :ok
    else
      {:error,
       %Color.InvalidColorError{value: luv, space: "Color.Luv", reason: "has a v' of zero"}}
    end
  end

  @doc """
  Converts a CIE `XYZ` color to an `L*u*v*` color.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.Luv{}}` tagged with the same illuminant and observer
    angle as the input `xyz`, or

  * `{:error, %Color.UnknownIlluminantError{}}` when the reference
    white's illuminant is unknown, or

  * `{:error, %Color.InvalidArgumentError{}}` when its observer angle
    is not `2` or `10`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> xyz = %Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2}
      iex> {:ok, luv} = Color.Luv.from_xyz(xyz)
      iex> {Float.round(luv.l, 3), Float.round(luv.u, 3), Float.round(luv.v, 3)}
      {100.0, 0.0, 0.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz) when is_valid_xyz(xyz) do
    illuminant = xyz.illuminant || :D65
    observer_angle = xyz.observer_angle || 2

    with {:ok, [xr, yr, zr]} <- Tristimulus.tristimulus(illuminant, observer_angle) do
      {l, u, v} = Lindbloom.xyz_to_luv({x, y, z}, {xr, yr, zr})

      {:ok,
       %__MODULE__{
         l: l,
         u: u,
         v: v,
         alpha: alpha,
         illuminant: illuminant,
         observer_angle: observer_angle
       }}
    end
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end
end
