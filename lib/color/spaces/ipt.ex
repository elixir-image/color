defmodule Color.IPT do
  @moduledoc """
  IPT perceptual color space (Ebner & Fairchild, 1998).

  IPT is a Lab-like opponent color space built on D65 and a simple
  non-linearity (`|x|^0.43`). It is the conceptual ancestor of Oklab
  and JzAzBz and is still used for gamut-mapping work because of its
  well-behaved hue linearity.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Lindbloom

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:i, :p, :t, :alpha]

  @typedoc """
  An IPT colour (Ebner & Fairchild 1998), the Oklab predecessor.
  Components `i` (intensity), `p` (protan-red/green) and `t`
  (tritan-yellow/blue) are unit-range floats.
  """
  @type t :: %__MODULE__{
          i: float() | nil,
          p: float() | nil,
          t: float() | nil,
          alpha: Color.Types.alpha()
        }

  # D65 XYZ -> LMS (Hunt-Pointer-Estevez with D65 scaling)
  @m1 [
    [0.4002, 0.7075, -0.0807],
    [-0.2280, 1.1500, 0.0612],
    [0.0000, 0.0000, 0.9184]
  ]

  # LMS' -> IPT
  @m2 [
    [0.4000, 0.4000, 0.2000],
    [4.4550, -4.8510, 0.3960],
    [0.8056, 0.3572, -1.1628]
  ]

  @m1_inv Lindbloom.invert3(@m1)
  @m2_inv Lindbloom.invert3(@m2)

  @doc """
  Converts CIE `XYZ` (D65, `Y ∈ [0, 1]`) to IPT.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  ### Returns

  * `{:ok, %Color.IPT{}}`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, ipt} = Color.IPT.from_xyz(%Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2})
      iex> {Float.round(ipt.i, 3), abs(ipt.p) < 1.0e-3, abs(ipt.t) < 1.0e-3}
      {1.0, true, true}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz) when is_valid_xyz(xyz) do
    lms = Lindbloom.rgb_to_xyz({x, y, z}, @m1)
    lms_p = nonlinear_triple(lms)
    {i, p, t} = Lindbloom.rgb_to_xyz(lms_p, @m2)

    {:ok, %__MODULE__{i: i, p: p, t: t, alpha: alpha}}
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end

  @doc """
  Converts IPT to CIE `XYZ` (D65, `Y ∈ [0, 1]`).

  ### Arguments

  * `ipt` is a `Color.IPT` struct.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged D65/2°.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.IPT.to_xyz(%Color.IPT{i: 1.0, p: 0.0, t: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9504, 1.0, 1.0889}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{i: i, p: p, t: t, alpha: alpha} = color)
      when is_channel(color.i) and is_channel(color.p) and is_channel(color.t) and
             is_alpha(color.alpha) do
    lms_p = Lindbloom.rgb_to_xyz({i, p, t}, @m2_inv)
    lms = nonlinear_inv_triple(lms_p)
    {x, y, z} = Lindbloom.rgb_to_xyz(lms, @m1_inv)

    {:ok, %Color.XYZ{x: x, y: y, z: z, alpha: alpha, illuminant: :D65, observer_angle: 2}}
  end

  def to_xyz(color) do
    Color.Validation.invalid(color, __MODULE__)
  end

  defp nonlinear_triple({a, b, c}) do
    {nl(a), nl(b), nl(c)}
  end

  defp nonlinear_inv_triple({a, b, c}) do
    {nl_inv(a), nl_inv(b), nl_inv(c)}
  end

  defp nl(v) when v >= 0 do
    :math.pow(v, 0.43)
  end

  defp nl(v) do
    -:math.pow(-v, 0.43)
  end

  defp nl_inv(v) when v >= 0 do
    :math.pow(v, 1 / 0.43)
  end

  defp nl_inv(v) do
    -:math.pow(-v, 1 / 0.43)
  end
end
