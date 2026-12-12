defmodule Color.CSS.Space do
  @moduledoc false

  # Helpers shared by `Color.CSS` and `Color.DesignTokens`, which both
  # follow the CSS Color 4 definitions of the predefined color spaces:
  #
  # * `display-p3`, `rec2020`, `prophoto-rgb` and `a98-rgb` channels
  #   are gamma-encoded. They are held as a linear `Color.RGB` in the
  #   `:P3_D65`, `:Rec2020`, `:ProPhoto` or `:Adobe` working space, so
  #   they are decoded on the way in and encoded on the way out.
  #
  # * `lab`, `lch` and `xyz-d50` are relative to D50, `xyz-d65` to D65,
  #   while `Color.convert/2` keeps the white of its input.
  #
  # * `hwb` is hue, whiteness and blackness, held as `Color.HSV`.

  alias Color.Conversion.Lindbloom

  # The working spaces CSS writes gamma-encoded.
  @encoded_working_spaces [:P3_D65, :Rec2020, :ProPhoto, :Adobe]

  # The `a98-rgb` transfer function is a pure gamma of 563/256.
  @a98_gamma 563 / 256

  # The `rec2020` transfer function is a pure gamma of 2.4, as the
  # current CSS Color 4 editor's draft defines it. It is not the
  # BT.2020 camera curve `Color.Rec2020` uses: the CSS curve is the
  # BT.1886 display response, so `color(rec2020 0.5 0.5 0.5)` is
  # `#787878`, not the `#8b8b8b` the BT.2020 curve gives.
  @rec2020_gamma 2.4

  # Below this encoded value the `prophoto-rgb` transfer function is
  # linear with slope 16 (CSS Color 4, section 10.6).
  @prophoto_linear_limit 16 / 512

  @doc false
  @spec encoded_working_spaces() :: [atom()]
  def encoded_working_spaces do
    @encoded_working_spaces
  end

  @doc false
  @spec encode_rgb(Color.RGB.t()) :: Color.RGB.t()
  def encode_rgb(%Color.RGB{working_space: space} = rgb) do
    %{rgb | r: encode(space, rgb.r), g: encode(space, rgb.g), b: encode(space, rgb.b)}
  end

  # A `Color.Rec2020` holds BT.2020-encoded channels, so it is
  # linearised with that curve and encoded again with the CSS one.
  @doc false
  @spec encode_rec2020(Color.Rec2020.t()) :: Color.RGB.t()
  def encode_rec2020(%Color.Rec2020{r: r, g: g, b: b, alpha: alpha}) do
    encode_rgb(%Color.RGB{
      r: bt2020_linear(r),
      g: bt2020_linear(g),
      b: bt2020_linear(b),
      alpha: alpha,
      working_space: :Rec2020
    })
  end

  @doc false
  @spec decode_rgb(Color.RGB.t()) :: Color.RGB.t()
  def decode_rgb(%Color.RGB{working_space: space} = rgb) do
    %{rgb | r: decode(space, rgb.r), g: decode(space, rgb.g), b: decode(space, rgb.b)}
  end

  @doc false
  @spec convert_d50(term(), module()) :: {:ok, struct()} | {:error, Exception.t()}
  def convert_d50(color, module) do
    with {:ok, xyz} <- convert_xyz(color, :D50) do
      module.from_xyz(xyz)
    end
  end

  @doc false
  @spec convert_xyz(term(), atom()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def convert_xyz(color, illuminant) do
    with {:ok, xyz} <- Color.convert(color, Color.XYZ) do
      Color.XYZ.adapt(xyz, illuminant)
    end
  end

  # CSS normalises a whiteness and blackness that sum past 1 to the
  # gray they describe before converting HWB to RGB.
  @doc false
  @spec hwb_to_hsv(number(), number(), number(), Color.Types.alpha()) :: Color.HSV.t()
  def hwb_to_hsv(hue, whiteness, blackness, alpha) when whiteness + blackness >= 1 do
    gray = whiteness / (whiteness + blackness)
    %Color.HSV{h: hue / 360, s: 0.0, v: gray, alpha: alpha}
  end

  def hwb_to_hsv(hue, whiteness, blackness, alpha) do
    value = 1 - blackness
    %Color.HSV{h: hue / 360, s: 1 - whiteness / value, v: value, alpha: alpha}
  end

  # Returns `{hue_degrees, whiteness, blackness}` with whiteness and
  # blackness in `[0, 1]`.
  @doc false
  @spec hsv_to_hwb(Color.HSV.t()) :: {float(), float(), float()}
  def hsv_to_hwb(%Color.HSV{h: h, s: s, v: v}) do
    {h * 360, (1 - s) * v, 1 - v}
  end

  # CSS extends each transfer function to negative values by
  # mirroring it, so out-of-gamut channels round-trip.
  defp encode(space, value) when value < 0 do
    -encode(space, -value)
  end

  defp encode(:P3_D65, value) do
    Lindbloom.srgb_compand(value)
  end

  defp encode(:Rec2020, value) do
    :math.pow(value, 1 / @rec2020_gamma)
  end

  defp encode(:ProPhoto, value) when value < @prophoto_linear_limit / 16 do
    value * 16
  end

  defp encode(:ProPhoto, value) do
    :math.pow(value, 1 / 1.8)
  end

  defp encode(:Adobe, value) do
    :math.pow(value, 1 / @a98_gamma)
  end

  defp decode(space, value) when value < 0 do
    -decode(space, -value)
  end

  defp decode(:P3_D65, value) do
    Lindbloom.srgb_inverse_compand(value)
  end

  defp decode(:Rec2020, value) do
    :math.pow(value, @rec2020_gamma)
  end

  defp decode(:ProPhoto, value) when value < @prophoto_linear_limit do
    value / 16
  end

  defp decode(:ProPhoto, value) do
    :math.pow(value, 1.8)
  end

  defp decode(:Adobe, value) do
    :math.pow(value, @a98_gamma)
  end

  defp bt2020_linear(value) when value < 0 do
    -bt2020_linear(-value)
  end

  defp bt2020_linear(value) do
    Lindbloom.rec2020_inverse_compand(value)
  end
end
