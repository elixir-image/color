defmodule Color.Lab do
  @moduledoc """
  CIE 1976 `L*a*b*` color space.

  Conversions between `L*a*b*` and `XYZ` use the formulas published by
  Bruce Lindbloom (http://www.brucelindbloom.com/index.html?Math.html)
  with the exact CIE constants `ε = 216/24389` and `κ = 24389/27`. The
  approximate 0.008856 / 7.787 forms found in many online references are
  not used.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Lindbloom
  alias Color.Tristimulus

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:l, :a, :b, :alpha, illuminant: :D65, observer_angle: 2]

  @type t :: %__MODULE__{
          l: number() | nil,
          a: number() | nil,
          b: number() | nil,
          alpha: number() | nil,
          illuminant: atom(),
          observer_angle: 2 | 10
        }

  @doc """
  Converts an `L*a*b*` color to a CIE `XYZ` color.

  ### Arguments

  * `lab` is a `Color.Lab` struct.

  * `options` is a keyword list.

  ### Options

  * `:illuminant` overrides the reference-white illuminant from the
    `lab` struct. Defaults to `lab.illuminant`.

  * `:observer_angle` overrides the observer angle (`2` or `10`).
    Defaults to `lab.observer_angle`.

  ### Returns

  * `{:ok, %Color.XYZ{}}` whose `Y` is on the same scale as the
    reference white (typically `Y ∈ [0, 1]`), or

  * `{:error, %Color.UnknownIlluminantError{}}` when the reference
    white's illuminant is unknown, or

  * `{:error, %Color.InvalidArgumentError{}}` when its observer angle
    is not `2` or `10`.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.Lab.to_xyz(%Color.Lab{l: 100.0, a: 0.0, b: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec to_xyz(t(), keyword()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(color, options \\ [])

  def to_xyz(%__MODULE__{l: l, a: a, b: b, alpha: alpha} = lab, options)
      when is_channel(lab.l) and is_channel(lab.a) and is_channel(lab.b) and is_alpha(lab.alpha) do
    with :ok <- Color.Options.check_keys(options, [:illuminant, :observer_angle]),
         illuminant = Keyword.get(options, :illuminant, lab.illuminant),
         observer_angle = Keyword.get(options, :observer_angle, lab.observer_angle),
         {:ok, [xr, yr, zr]} <- Tristimulus.tristimulus(illuminant, observer_angle) do
      {x, y, z} = Lindbloom.lab_to_xyz({l, a, b}, {xr, yr, zr})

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

  @doc """
  Converts a CIE `XYZ` color to an `L*a*b*` color.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct. Its `:illuminant` and `:observer_angle`
    fields select the reference white.

  ### Returns

  * `{:ok, %Color.Lab{}}` tagged with the same illuminant and observer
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
      iex> {:ok, lab} = Color.Lab.from_xyz(xyz)
      iex> {Float.round(lab.l, 3), Float.round(lab.a, 3), Float.round(lab.b, 3)}
      {100.0, 0.0, 0.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz) when is_valid_xyz(xyz) do
    illuminant = xyz.illuminant || :D65
    observer_angle = xyz.observer_angle || 2

    with {:ok, [xr, yr, zr]} <- Tristimulus.tristimulus(illuminant, observer_angle) do
      {l, a, b} = Lindbloom.xyz_to_lab({x, y, z}, {xr, yr, zr})

      {:ok,
       %__MODULE__{
         l: l,
         a: a,
         b: b,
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
