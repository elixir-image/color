defmodule Color.DesignTokens.Decoder do
  @moduledoc false

  # Decoder for DTCG 2025.10 color tokens. Accepts either a full
  # token (with "$type" / "$value") or a bare "$value" map, and
  # returns {:ok, struct} or {:error, exception}.

  import Color.Guards, only: [is_channel: 1]

  alias Color.CSS.Space
  alias Color.DesignTokensDecodeError

  # The DTCG 2025.10 color spaces, plus `xyz`, accepted as `xyz-d65`.
  @spaces [
    "srgb",
    "srgb-linear",
    "hsl",
    "hwb",
    "lab",
    "lch",
    "oklab",
    "oklch",
    "display-p3",
    "a98-rgb",
    "prophoto-rgb",
    "rec2020",
    "xyz",
    "xyz-d50",
    "xyz-d65"
  ]

  @encoded_rgb_spaces %{
    "display-p3" => :P3_D65,
    "rec2020" => :Rec2020,
    "prophoto-rgb" => :ProPhoto
  }

  @xyz_spaces %{
    "xyz" => :D65,
    "xyz-d65" => :D65,
    "xyz-d50" => :D50
  }

  @doc """
  Decodes a DTCG color token (or bare `$value` map) into a
  `Color.*` struct.
  """
  @spec decode(map() | binary()) :: {:ok, struct()} | {:error, Exception.t()}
  def decode(input)

  # Alias token — we don't resolve aliases in v1.
  def decode(<<"{", _::binary>> = alias_string) do
    {:error,
     %DesignTokensDecodeError{
       reason: :alias_not_resolved,
       detail:
         "Design token alias #{inspect(alias_string)} cannot be decoded in isolation. " <>
           "Resolve aliases in the caller before handing values to this module."
     }}
  end

  def decode(%{"$type" => "color", "$value" => value}) do
    decode(value)
  end

  def decode(%{"$type" => type}) when is_binary(type) and type != "color" do
    {:error,
     %DesignTokensDecodeError{
       reason: :not_a_color_token,
       detail: "$type was #{inspect(type)}, expected \"color\""
     }}
  end

  # Bare $value map — the normal path.
  def decode(%{"colorSpace" => space, "components" => components} = value)
      when is_binary(space) and is_list(components) do
    alpha = Map.get(value, "alpha")

    with :ok <- validate_alpha(alpha),
         {:ok, numbers} <- numbers(space, components) do
      from_components(space, numbers, alpha_or_nil(alpha))
    end
  end

  # Only a hex fallback given. The spec says hex is optional but
  # when it's the only usable payload we should accept it.
  def decode(%{"hex" => hex}) when is_binary(hex) do
    case Color.new(hex) do
      {:ok, srgb} ->
        {:ok, srgb}

      {:error, _} ->
        {:error, %DesignTokensDecodeError{reason: :bad_hex, detail: inspect(hex)}}
    end
  end

  def decode(%{}) do
    {:error,
     %DesignTokensDecodeError{
       reason: :missing_field,
       detail: "token $value must contain \"colorSpace\" + \"components\" or at least \"hex\""
     }}
  end

  def decode(other) do
    {:error,
     %DesignTokensDecodeError{
       reason: :not_a_color_token,
       detail: "expected a map, got #{inspect(other)}"
     }}
  end

  # ---- per-space construction --------------------------------------------
  #
  # Components follow the DTCG ranges, which are the CSS Color 4 ones:
  # `hsl` and `hwb` take a hue in degrees and percentages as 0..100,
  # `lab` and `lch` are relative to D50, and `display-p3`, `rec2020`,
  # `prophoto-rgb` and `a98-rgb` are gamma-encoded.

  defp from_components("srgb", [r, g, b], alpha) do
    ok(%Color.SRGB{r: r, g: g, b: b, alpha: alpha})
  end

  defp from_components("srgb-linear", [r, g, b], alpha) do
    ok(%Color.RGB{r: r, g: g, b: b, alpha: alpha, working_space: :SRGB})
  end

  defp from_components("hsl", [h, s, l], alpha) do
    ok(%Color.HSL{h: h / 360, s: s / 100, l: l / 100, alpha: alpha})
  end

  defp from_components("hwb", [h, w, b], alpha) do
    ok(Space.hwb_to_hsv(h, w / 100, b / 100, alpha))
  end

  defp from_components("lab", [l, a, b], alpha) do
    ok(%Color.Lab{l: l, a: a, b: b, alpha: alpha, illuminant: :D50, observer_angle: 2})
  end

  defp from_components("lch", [l, c, h], alpha) do
    ok(%Color.LCHab{l: l, c: c, h: h, alpha: alpha, illuminant: :D50, observer_angle: 2})
  end

  defp from_components("oklab", [l, a, b], alpha) do
    ok(%Color.Oklab{l: l, a: a, b: b, alpha: alpha})
  end

  defp from_components("oklch", [l, c, h], alpha) do
    ok(%Color.Oklch{l: l, c: c, h: h, alpha: alpha})
  end

  defp from_components("a98-rgb", [r, g, b], alpha) do
    ok(%Color.AdobeRGB{r: r, g: g, b: b, alpha: alpha})
  end

  defp from_components(space, [r, g, b], alpha) when is_map_key(@encoded_rgb_spaces, space) do
    working_space = Map.fetch!(@encoded_rgb_spaces, space)
    encoded = %Color.RGB{r: r, g: g, b: b, alpha: alpha, working_space: working_space}
    ok(Space.decode_rgb(encoded))
  end

  defp from_components(space, [x, y, z], alpha) when is_map_key(@xyz_spaces, space) do
    illuminant = Map.fetch!(@xyz_spaces, space)
    ok(%Color.XYZ{x: x, y: y, z: z, alpha: alpha, illuminant: illuminant, observer_angle: 2})
  end

  defp from_components(space, components, _alpha) do
    {:error,
     %DesignTokensDecodeError{
       reason: :bad_components,
       detail: "#{inspect(space)} expects 3 components, got #{inspect(components)}"
     }}
  end

  # Checks the space and turns every component into a float. The DTCG
  # `"none"` keyword marks a missing component; it is read as zero,
  # the neutral value, as `Color.CSS.parse/1` reads CSS `none`.
  defp numbers(space, components) do
    cond do
      space not in @spaces ->
        {:error,
         %DesignTokensDecodeError{
           reason: :unknown_color_space,
           detail: "#{inspect(space)} with components #{inspect(components)}"
         }}

      Enum.all?(components, &component?/1) ->
        {:ok, Enum.map(components, &number/1)}

      true ->
        {:error,
         %DesignTokensDecodeError{
           reason: :bad_components,
           detail:
             "components must be numbers in [-1.0e15, 1.0e15] or \"none\", got #{inspect(components)}"
         }}
    end
  end

  defp component?(component) do
    is_channel(component) or component == "none"
  end

  defp number("none") do
    0.0
  end

  defp number(n) do
    n * 1.0
  end

  # ---- validators --------------------------------------------------------

  defp validate_alpha(nil) do
    :ok
  end

  defp validate_alpha(a) when is_number(a) and a >= 0 and a <= 1 do
    :ok
  end

  defp validate_alpha(other) do
    {:error, %DesignTokensDecodeError{reason: :bad_alpha, detail: inspect(other)}}
  end

  defp alpha_or_nil(nil) do
    nil
  end

  defp alpha_or_nil(a) when is_number(a) do
    a * 1.0
  end

  defp ok(struct) do
    {:ok, struct}
  end
end
