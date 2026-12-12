defmodule Color.DesignTokens.Encoder do
  @moduledoc false

  # Per-space encoders for the W3C DTCG 2025.10 Color spec.
  #
  # Each encode/1 clause pattern-matches a Color.* struct and
  # returns a map shaped as DTCG's `$value`:
  #
  #   %{
  #     "colorSpace" => "oklch",
  #     "components" => [l, c, h],
  #     "alpha" => 1.0,
  #     "hex" => "#rrggbb"
  #   }
  #
  # Hex fallback is always emitted — it's cheap and doubles the
  # compatibility with tools that don't yet grok Oklab / Oklch.

  alias Color.CSS.Space

  # The working spaces DTCG names, all written gamma-encoded.
  @encoded_rgb_names %{
    P3_D65: "display-p3",
    Rec2020: "rec2020",
    ProPhoto: "prophoto-rgb",
    Adobe: "a98-rgb"
  }

  @doc """
  Encodes a `Color.*` struct into a DTCG `$value` map.

  If the struct is not in the caller's desired target space, the
  caller should convert it first via `Color.convert/2`.
  """
  @spec encode(struct()) :: map()
  def encode(struct)

  def encode(%Color.SRGB{r: r, g: g, b: b, alpha: alpha} = color) do
    value("srgb", [r, g, b], alpha, color)
  end

  # DTCG takes the hue in degrees and percentages as 0..100.
  def encode(%Color.HSL{h: h, s: s, l: l, alpha: alpha} = color) do
    value("hsl", [h * 360, s * 100, l * 100], alpha, color)
  end

  def encode(%Color.HSV{alpha: alpha} = color) do
    {h, w, b} = Space.hsv_to_hwb(color)
    value("hwb", [h, w * 100, b * 100], alpha, color)
  end

  # DTCG `lab` and `lch` are relative to D50, as in CSS.
  def encode(%Color.Lab{illuminant: :D50, observer_angle: 2} = lab) do
    value("lab", [lab.l, lab.a, lab.b], lab.alpha, lab)
  end

  def encode(%Color.Lab{} = lab) do
    lab
    |> to_d50!(Color.Lab)
    |> encode()
  end

  def encode(%Color.LCHab{illuminant: :D50, observer_angle: 2} = lch) do
    value("lch", [lch.l, lch.c, lch.h], lch.alpha, lch)
  end

  def encode(%Color.LCHab{} = lch) do
    lch
    |> to_d50!(Color.LCHab)
    |> encode()
  end

  def encode(%Color.Oklab{l: l, a: a, b: b, alpha: alpha} = color) do
    value("oklab", [l, a, b], alpha, color)
  end

  def encode(%Color.Oklch{l: l, c: c, h: h, alpha: alpha} = color) do
    value("oklch", [l, c, h], alpha, color)
  end

  def encode(%Color.AdobeRGB{r: r, g: g, b: b, alpha: alpha} = color) do
    value("a98-rgb", [r, g, b], alpha, color)
  end

  # CSS and DTCG `rec2020` use a 2.4 gamma, not the BT.2020 curve
  # `Color.Rec2020` holds, so the channels are encoded again.
  def encode(%Color.Rec2020{alpha: alpha} = color) do
    encoded = Space.encode_rec2020(color)
    value("rec2020", [encoded.r, encoded.g, encoded.b], alpha, color)
  end

  # DTCG has `xyz-d50` and `xyz-d65`; any other white is adapted to
  # D65.
  def encode(%Color.XYZ{illuminant: :D50, observer_angle: 2} = xyz) do
    value("xyz-d50", [xyz.x, xyz.y, xyz.z], xyz.alpha, xyz)
  end

  def encode(%Color.XYZ{illuminant: illuminant, observer_angle: angle} = xyz)
      when illuminant in [nil, :D65] and angle in [nil, 2] do
    value("xyz-d65", [xyz.x, xyz.y, xyz.z], xyz.alpha, xyz)
  end

  def encode(%Color.XYZ{} = xyz) do
    case Color.XYZ.adapt(xyz, :D65) do
      {:ok, d65} -> encode(d65)
      {:error, exception} -> raise exception
    end
  end

  def encode(%Color.RGB{working_space: :SRGB, r: r, g: g, b: b, alpha: alpha} = rgb) do
    value("srgb-linear", [r, g, b], alpha, rgb)
  end

  # The working spaces DTCG names are gamma-encoded, as in CSS. Any
  # other working space is written as `xyz-d65`.
  def encode(%Color.RGB{working_space: space} = rgb) when is_map_key(@encoded_rgb_names, space) do
    encoded = Space.encode_rgb(rgb)

    value(
      Map.fetch!(@encoded_rgb_names, space),
      [encoded.r, encoded.g, encoded.b],
      rgb.alpha,
      rgb
    )
  end

  def encode(%Color.RGB{} = rgb) do
    case Color.RGB.to_xyz(rgb) do
      {:ok, xyz} -> encode(xyz)
      {:error, exception} -> raise exception
    end
  end

  # For every other supported struct, the caller is expected to
  # convert first. If they haven't, it's a programmer error — raise.
  def encode(other) do
    raise ArgumentError,
          "Color.DesignTokens does not support encoding #{inspect(other.__struct__)} directly. " <>
            "Convert via Color.convert/2 to one of the DTCG-supported spaces first " <>
            "(SRGB, HSL, HSV, Lab, LCHab, Oklab, Oklch, XYZ, AdobeRGB, Rec2020 or RGB)."
  end

  # ---- helpers ------------------------------------------------------------

  defp value(space, components, alpha, original_struct) do
    base =
      put_hex(
        %{"colorSpace" => space, "components" => Enum.map(components, &round_component/1)},
        original_struct
      )

    case alpha do
      nil -> base
      a when is_number(a) -> Map.put(base, "alpha", round_component(a))
    end
  end

  # DTCG components are numbers. We round to 6 decimal places
  # which is lossless enough for any practical re-decode.
  defp round_component(nil) do
    0.0
  end

  defp round_component(n) when is_float(n) do
    Float.round(n, 6)
  end

  defp round_component(n) when is_integer(n) do
    n * 1.0
  end

  defp round_component(n) do
    n
  end

  # DTCG requires six-digit hex: the alpha is in its own field.
  defp put_hex(map, struct) do
    case Color.to_hex(struct) do
      {:ok, <<hex::binary-size(7), _alpha::binary>>} -> Map.put(map, "hex", hex)
      {:error, _exception} -> map
    end
  end

  defp to_d50!(color, module) do
    case Space.convert_d50(color, module) do
      {:ok, d50} -> d50
      {:error, exception} -> raise exception
    end
  end
end
