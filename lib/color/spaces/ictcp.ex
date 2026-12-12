defmodule Color.ICtCp do
  @moduledoc """
  ICtCp color space (ITU-R BT.2100).

  ICtCp is the HDR/WCG color space used by Dolby Vision, HDR10+ and
  Rec. 2100. It operates on Rec. 2020 primaries with either the PQ
  (default) or HLG transfer function. Use PQ for cinema/OTT, HLG for
  broadcast.

  The `:transfer` field selects the transfer function — `:pq`
  (default) or `:hlg`.

  PQ is an absolute transfer function: input `1.0` corresponds to
  10,000 cd/m². Since our `Color.XYZ` uses `Y = 1.0` for the reference
  white, we scale by a `:reference_luminance` option (default
  `100` cd/m², matching SDR diffuse white) before encoding and
  divide on the way back.

  """

  @behaviour Color.Behaviour

  alias Color.Conversion.Lindbloom

  @transfers [:pq, :hlg]

  import Color.Guards, only: [is_alpha: 1, is_channel: 1, is_valid_xyz: 1]

  defstruct [:i, :ct, :cp, :alpha, transfer: :pq]

  @typedoc """
  An ITP (ICtCp) colour for HDR signals (Rec. 2100). `i` is intensity,
  `ct` and `cp` are the tritan / protan chroma channels. The
  `:transfer` field selects PQ (`:pq`, the default) or HLG (`:hlg`).
  """
  @type t :: %__MODULE__{
          i: float() | nil,
          ct: float() | nil,
          cp: float() | nil,
          alpha: Color.Types.alpha(),
          transfer: :pq | :hlg
        }

  # Rec.2020 linear RGB -> LMS (from BT.2100)
  @rgb_to_lms [
    [1688 / 4096, 2146 / 4096, 262 / 4096],
    [683 / 4096, 2951 / 4096, 462 / 4096],
    [99 / 4096, 309 / 4096, 3688 / 4096]
  ]

  @lms_to_rgb Lindbloom.invert3(@rgb_to_lms)

  # LMS' -> ICtCp (BT.2100)
  @lms_to_ictcp [
    [0.5, 0.5, 0.0],
    [6610 / 4096, -13_613 / 4096, 7003 / 4096],
    [17_933 / 4096, -17_390 / 4096, -543 / 4096]
  ]

  @ictcp_to_lms Lindbloom.invert3(@lms_to_ictcp)

  @doc """
  Converts CIE `XYZ` (D65) to ICtCp using the PQ transfer function.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct.

  * `options` is a keyword list.

  ### Options

  * `:transfer` is `:pq` (default) or `:hlg`.

  * `:reference_luminance` is the luminance in cd/m² of `Y = 1.0`.
    Defaults to `100`, SDR diffuse white.

  ### Returns

  * `{:ok, %Color.ICtCp{}}` with `transfer: :pq`, or

  * `{:error, %Color.InvalidArgumentError{}}` for an unknown option or
    an option value that is not valid, or

  * `{:error, exception}` when the conversion through Rec. 2020 RGB
    fails.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> {:ok, ictcp} = Color.ICtCp.from_xyz(%Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2})
      iex> Float.round(ictcp.i, 3)
      0.508

  """
  @spec from_xyz(Color.XYZ.t(), keyword()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(xyz, options \\ [])

  def from_xyz(%Color.XYZ{} = xyz, options) when is_valid_xyz(xyz) do
    with :ok <- Color.Options.check_keys(options, [:transfer, :reference_luminance]),
         {:ok, transfer} <- transfer(options),
         {:ok, ref} <- Color.Options.positive_number(options, :reference_luminance, 100),
         {:ok, rgb} <- Color.RGB.from_xyz(xyz, :Rec2020) do
      scale = ref / 10_000
      lms_raw = Lindbloom.rgb_to_xyz({rgb.r, rgb.g, rgb.b}, @rgb_to_lms)
      lms_scaled = scale_triple(lms_raw, scale)
      lms_p = encode_triple(lms_scaled, transfer)
      {i, ct, cp} = Lindbloom.rgb_to_xyz(lms_p, @lms_to_ictcp)

      {:ok, %__MODULE__{i: i, ct: ct, cp: cp, alpha: rgb.alpha, transfer: transfer}}
    end
  end

  def from_xyz(other, _options) do
    Color.Validation.invalid_xyz(other)
  end

  @doc """
  Converts ICtCp to CIE `XYZ` (D65).

  ### Arguments

  * `ictcp` is a `Color.ICtCp` struct. Its `:transfer` field selects
    the transfer function.

  * `options` is a keyword list.

  ### Options

  * `:reference_luminance` is the luminance in cd/m² of `Y = 1.0`.
    Defaults to `100`, SDR diffuse white.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged D65/2°, by way of linear Rec. 2020 RGB,
    or

  * `{:error, %Color.InvalidArgumentError{}}` for an unknown option or
    an option value that is not valid, or

  * `{:error, exception}` when the conversion through Rec. 2020 RGB
    fails.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter, or

  * `{:error, %Color.InvalidColorError{}}` when its LMS' signals are
    outside the range its transfer function decodes.

  ### Example

      iex> {:ok, xyz} = Color.ICtCp.to_xyz(%Color.ICtCp{i: 0.5, ct: 0.0, cp: 0.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.8768, 0.9225, 1.0044}

  """
  @spec to_xyz(t(), keyword()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(ictcp, options \\ [])

  def to_xyz(%__MODULE__{} = ictcp, options)
      when is_channel(ictcp.i) and is_channel(ictcp.ct) and is_channel(ictcp.cp) and
             is_alpha(ictcp.alpha) and ictcp.transfer in [:pq, :hlg] do
    with :ok <- Color.Options.check_keys(options, [:reference_luminance]),
         {:ok, ref} <- Color.Options.positive_number(options, :reference_luminance, 100) do
      ictcp_to_xyz(ictcp, ref)
    end
  end

  def to_xyz(color, _options) do
    Color.Validation.invalid(color, __MODULE__)
  end

  defp ictcp_to_xyz(
         %__MODULE__{i: i, ct: ct, cp: cp, alpha: alpha, transfer: transfer} = ictcp,
         ref
       ) do
    scale = ref / 10_000

    lms_p = Lindbloom.rgb_to_xyz({i, ct, cp}, @ictcp_to_lms)

    with {:ok, lms_scaled} <- decode_triple(lms_p, transfer, ictcp) do
      lms = scale_triple(lms_scaled, 1 / scale)
      {r, g, b} = Lindbloom.rgb_to_xyz(lms, @lms_to_rgb)

      Color.RGB.to_xyz(%Color.RGB{r: r, g: g, b: b, alpha: alpha, working_space: :Rec2020})
    end
  end

  defp scale_triple({a, b, c}, s) do
    {a * s, b * s, c * s}
  end

  defp transfer(options) do
    transfer = Keyword.get(options, :transfer, :pq)

    if transfer in @transfers do
      {:ok, transfer}
    else
      {:error,
       %Color.InvalidArgumentError{argument: :transfer, value: transfer, valid: @transfers}}
    end
  end

  defp encode_triple({a, b, c}, :pq) do
    {
      Lindbloom.pq_compand(a),
      Lindbloom.pq_compand(b),
      Lindbloom.pq_compand(c)
    }
  end

  defp encode_triple({a, b, c}, :hlg) do
    {
      Lindbloom.hlg_compand(a),
      Lindbloom.hlg_compand(b),
      Lindbloom.hlg_compand(c)
    }
  end

  # A signal the transfer function cannot decode (above the PQ peak,
  # or so high the HLG exponential overflows) is an error.
  defp decode_triple({a, b, c}, :pq, ictcp) do
    if Lindbloom.pq_decodable?(a) and Lindbloom.pq_decodable?(b) and
         Lindbloom.pq_decodable?(c) do
      {:ok,
       {
         Lindbloom.pq_inverse_compand(a),
         Lindbloom.pq_inverse_compand(b),
         Lindbloom.pq_inverse_compand(c)
       }}
    else
      undecodable(ictcp)
    end
  end

  defp decode_triple({a, b, c}, :hlg, ictcp) do
    if Lindbloom.hlg_decodable?(a) and Lindbloom.hlg_decodable?(b) and
         Lindbloom.hlg_decodable?(c) do
      {:ok,
       {
         Lindbloom.hlg_inverse_compand(a),
         Lindbloom.hlg_inverse_compand(b),
         Lindbloom.hlg_inverse_compand(c)
       }}
    else
      undecodable(ictcp)
    end
  end

  defp undecodable(%__MODULE__{transfer: transfer} = ictcp) do
    {:error,
     %Color.InvalidColorError{
       value: ictcp,
       space: "Color.ICtCp",
       reason: "is outside the range the #{transfer} transfer function decodes"
     }}
  end
end
