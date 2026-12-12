defmodule Color.XyY do
  @moduledoc """
  CIE xyY color space — chromaticity coordinates `x`, `y` and luminance `Y`.

  Conversions use the Lindbloom formulas. The `Y` channel carries the
  luminance on the same scale as CIE XYZ (typically `Y ∈ [0, 1]`).

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Lindbloom
  alias Color.Tristimulus

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct x: nil,
            y: nil,
            yY: 1.0,
            alpha: nil,
            illuminant: :D65,
            observer_angle: 2

  @typedoc """
  CIE xyY chromaticity (`x`, `y`) plus luminance (`yY`). Useful for
  reasoning about gamut on a chromaticity diagram.
  """
  @type t :: %__MODULE__{
          x: float() | nil,
          y: float() | nil,
          yY: float() | nil,
          alpha: Color.Types.alpha(),
          illuminant: Color.Types.illuminant(),
          observer_angle: Color.Types.observer()
        }

  @doc """
  Converts an `xyY` color to CIE `XYZ`.

  ### Arguments

  * `xyy` is a `Color.XyY` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}`, or

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter, or

  * `{:error, %Color.InvalidColorError{}}` when `y` is so near zero
    that X or Z would be larger in magnitude than `1.0e15`.

  ### Example

      iex> {:ok, xyz} = Color.XyY.to_xyz(%Color.XyY{x: 0.31271, y: 0.32902, yY: 1.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9504, 1.0, 1.0889}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{x: x, y: y, yY: yy, alpha: alpha} = xyy)
      when is_channel(xyy.x) and is_channel(xyy.y) and is_channel(xyy.yY) and is_alpha(xyy.alpha) do
    with :ok <- Color.Validation.validate_parameters(xyy),
         :ok <- check_xyz_bounded(xyy) do
      {xi, yi, zi} = Lindbloom.xyy_to_xyz({x, y, yy})

      {:ok,
       %Color.XYZ{
         x: xi,
         y: yi,
         z: zi,
         alpha: alpha,
         illuminant: xyy.illuminant,
         observer_angle: xyy.observer_angle
       }}
    end
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  # Legacy list-based helpers used at compile time by Color.Tristimulus.
  # These do NOT participate in the to_xyz/1 callback shape — the
  # struct clause above is the one and only canonical implementation.

  @doc false
  def to_xyz_list(["_", "_"]) do
    nil
  end

  def to_xyz_list([x, y]) do
    to_xyz_list([x, y, 1.0])
  end

  def to_xyz_list([x, y, yY]) do
    xi = x * yY / y
    yi = yY
    zi = (1.0 - x - y) * yY / y
    [xi, yi, zi]
  end

  @doc """
  Converts a CIE `XYZ` color to `xyY`.

  When `X + Y + Z = 0` the chromaticity is taken from the `xyz`'s
  reference white, as prescribed by Lindbloom.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.XyY{}}`, or

  * `{:error, %Color.UnknownIlluminantError{}}` when the reference
    white's illuminant is unknown, or

  * `{:error, %Color.InvalidArgumentError{}}` when its observer angle
    is not `2` or `10`, or

  * `{:error, %Color.InvalidColorError{}}` when X + Y + Z is so near
    zero that x or y would be larger in magnitude than `1.0e15`, or

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> xyz = %Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2}
      iex> {:ok, xyy} = Color.XyY.from_xyz(xyz)
      iex> {Float.round(xyy.x, 5), Float.round(xyy.y, 5), Float.round(xyy.yY, 4)}
      {0.31273, 0.32902, 1.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz) when is_valid_xyz(xyz) do
    illuminant = xyz.illuminant || :D65
    observer_angle = xyz.observer_angle || 2

    with {:ok, [xr, yr, zr]} <- Tristimulus.tristimulus(illuminant, observer_angle),
         :ok <- check_chromaticity_bounded(xyz) do
      {xc, yc, yy} = Lindbloom.xyz_to_xyy({x, y, z}, {xr, yr, zr})

      {:ok,
       %__MODULE__{
         x: xc,
         y: yc,
         yY: yy,
         alpha: alpha,
         illuminant: illuminant,
         observer_angle: observer_angle
       }}
    end
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end

  # X = x Y / y and Z = (1 - x - y) Y / y. A y so near zero that either
  # would be larger in magnitude than a channel may be is an error,
  # rather than a quotient that overflows.
  defp check_xyz_bounded(%__MODULE__{x: x, y: y, yY: yy} = xyy) do
    if y == 0 or (bounded_ratio?(x * yy, y) and bounded_ratio?((1 - x - y) * yy, y)) do
      :ok
    else
      unbounded(xyy, "its XYZ")
    end
  end

  # x = X / (X + Y + Z) and y = Y / (X + Y + Z), the same for an XYZ
  # whose components nearly cancel.
  defp check_chromaticity_bounded(%Color.XYZ{x: x, y: y, z: z} = xyz) do
    sum = x + y + z

    if sum == 0 or (bounded_ratio?(x, sum) and bounded_ratio?(y, sum)) do
      :ok
    else
      unbounded(xyz, "its chromaticity")
    end
  end

  defp bounded_ratio?(numerator, denominator) do
    abs(numerator) <= abs(denominator) * Color.Guards.max_channel()
  end

  defp unbounded(color, what) do
    {:error,
     %Color.InvalidColorError{
       value: color,
       reason: "#{what} would be larger in magnitude than #{Color.Guards.max_channel()}"
     }}
  end
end
