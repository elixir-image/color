defmodule Color.SRGB do
  @moduledoc """
  sRGB color space, using the Lindbloom sRGB working space
  (primaries from IEC 61966-2-1, D65 reference white) and the sRGB
  companding function.

  Channels `r`, `g` and `b` are unit floats in the nominal range `[0, 1]`.
  The legacy 0..255 convention is not used — convert with
  `scale255/1` / `unscale255/1` if you need 8-bit values.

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

  {:ok, info} = Color.RGB.WorkingSpace.rgb_conversion_matrix(:SRGB)
  @to_xyz_matrix info.to_xyz
  @from_xyz_matrix info.from_xyz
  @illuminant info.illuminant
  @observer_angle info.observer_angle

  # The digits in `#rgb`, `#rgba`, `#rrggbb` and `#rrggbbaa`.
  @hex_lengths [3, 4, 6, 8]

  @doc """
  Converts an sRGB color to a CIE `XYZ` color.

  ### Arguments

  * `srgb` is a `Color.SRGB` struct with unit-range channels.

  ### Returns

  * `{:ok, %Color.XYZ{}}` tagged with the sRGB working space illuminant
    (`:D65`, 2° observer). `Y ∈ [0, 1]`.

  * `{:error, exception}` when the struct is not a valid color of
    this space: a channel that is not a number in `[-1.0e15, 1.0e15]`,
    an alpha outside `[0, 1]`, or an unknown parameter.

  ### Example

      iex> {:ok, xyz} = Color.SRGB.to_xyz(%Color.SRGB{r: 1.0, g: 1.0, b: 1.0})
      iex> {Float.round(xyz.x, 4), Float.round(xyz.y, 4), Float.round(xyz.z, 4)}
      {0.9505, 1.0, 1.0888}

  """
  @spec to_xyz(t()) :: {:ok, Color.XYZ.t()} | {:error, Exception.t()}
  def to_xyz(%__MODULE__{r: r, g: g, b: b, alpha: alpha} = color)
      when is_channel(color.r) and is_channel(color.g) and is_channel(color.b) and
             is_alpha(color.alpha) do
    linear = {
      Lindbloom.srgb_inverse_compand(r),
      Lindbloom.srgb_inverse_compand(g),
      Lindbloom.srgb_inverse_compand(b)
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
  Converts a CIE `XYZ` color to sRGB.

  This assumes the `xyz` is already in the sRGB working space's reference
  white (D65/2°). If your `XYZ` is under a different illuminant, adapt it
  with `Color.ChromaticAdaptation` first.

  ### Arguments

  * `xyz` is a `Color.XYZ` struct on the `Y ∈ [0, 1]` scale.

  ### Returns

  * `{:ok, %Color.SRGB{}}`.

  * `{:error, exception}` when `xyz` is not a `Color.XYZ` struct, or has
    a channel that is not a number in `[-1.0e15, 1.0e15]` or an alpha
    outside `[0, 1]`.

  ### Example

      iex> xyz = %Color.XYZ{x: 0.95047, y: 1.0, z: 1.08883, illuminant: :D65, observer_angle: 2}
      iex> {:ok, srgb} = Color.SRGB.from_xyz(xyz)
      iex> {Float.round(srgb.r, 4), Float.round(srgb.g, 4), Float.round(srgb.b, 4)}
      {1.0, 1.0, 1.0}

  """
  @spec from_xyz(Color.XYZ.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_xyz(%Color.XYZ{x: x, y: y, z: z, alpha: alpha} = xyz) when is_valid_xyz(xyz) do
    {lr, lg, lb} = Lindbloom.xyz_to_rgb({x, y, z}, @from_xyz_matrix)

    {:ok,
     %__MODULE__{
       r: Lindbloom.srgb_compand(lr),
       g: Lindbloom.srgb_compand(lg),
       b: Lindbloom.srgb_compand(lb),
       alpha: alpha
     }}
  end

  def from_xyz(other) do
    Color.Validation.invalid_xyz(other)
  end

  @doc """
  Scales unit-range sRGB channels to the conventional 0..255 byte range.

  ### Arguments

  * `srgb` is a `Color.SRGB` struct with unit-range channels.

  ### Returns

  * A `{r, g, b}` tuple of floats in `[0, 255]`.

  ### Example

      iex> Color.SRGB.scale255(%Color.SRGB{r: 1.0, g: 0.5, b: 0.0})
      {255.0, 127.5, 0.0}

  """
  @spec scale255(t()) :: {number(), number(), number()}
  def scale255(%__MODULE__{r: r, g: g, b: b}) do
    {r * 255, g * 255, b * 255}
  end

  @doc """
  Builds an sRGB struct from 0..255 byte channels.

  ### Arguments

  * `rgb` is an `{r, g, b}` tuple of numbers in `[0, 255]`.

  * `alpha` is an optional alpha value, defaults to `nil`.

  ### Returns

  * A `Color.SRGB` struct with unit-range channels.

  ### Example

      iex> Color.SRGB.unscale255({255, 0, 0})
      %Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: nil}

  """
  @spec unscale255({number(), number(), number()}, Color.Types.alpha()) :: t()
  def unscale255({r, g, b}, alpha \\ nil) do
    %__MODULE__{r: r / 255, g: g / 255, b: b / 255, alpha: alpha}
  end

  @doc """
  Parses a CSS hex color or CSS named color into an sRGB struct.

  Accepts any of the CSS Color Module Level 4 hex forms:

  * `#RGB` — 4-bit-per-channel shorthand (e.g. `#f80`).

  * `#RGBA` — shorthand with alpha.

  * `#RRGGBB` — 8-bit per channel.

  * `#RRGGBBAA` — 8-bit per channel with alpha.

  The leading `#` is optional. Parsing is case-insensitive. Any other
  string is looked up in `Color.CSS.Names`, so named colors like
  `"rebeccapurple"` also work.

  ### Arguments

  * `input` is a string.

  ### Returns

  * `{:ok, %Color.SRGB{}}` with unit-range channels.

  * `{:error, reason}` if the input can't be parsed.

  ### Examples

      iex> {:ok, red} = Color.SRGB.parse("#ff0000")
      iex> {red.r, red.g, red.b}
      {1.0, 0.0, 0.0}

      iex> {:ok, c} = Color.SRGB.parse("#f80")
      iex> {c.r, c.g, c.b}
      {1.0, 0.5333333333333333, 0.0}

      iex> {:ok, c} = Color.SRGB.parse("rebeccapurple")
      iex> {c.r, c.g, c.b}
      {0.4, 0.2, 0.6}

      iex> {:ok, c} = Color.SRGB.parse("#ff000080")
      iex> {c.r, c.g, c.b, Float.round(c.alpha, 4)}
      {1.0, 0.0, 0.0, 0.502}

  """
  @spec parse(String.t()) :: {:ok, t()} | {:error, Exception.t()}
  def parse("#" <> rest) do
    parse_hex(rest)
  end

  def parse(string) when is_binary(string) do
    if hex_like?(string) do
      parse_hex(string)
    else
      from_name(string)
    end
  end

  def parse(other) do
    {:error,
     %Color.InvalidColorError{value: other, reason: "expected a hex string or color name"}}
  end

  # Builds the struct for a CSS named color. `transparent` is the one
  # name that carries an alpha: CSS Color 4 defines it as transparent
  # black, `rgb(0 0 0 / 0)`.
  @doc false
  @spec from_name(atom() | String.t()) :: {:ok, t()} | {:error, Exception.t()}
  def from_name(name) when is_atom(name) do
    name
    |> Atom.to_string()
    |> from_name()
  end

  def from_name(name) when is_binary(name) do
    with {:ok, rgb} <- Color.CSS.Names.lookup(name) do
      {:ok, unscale255(rgb, name_alpha(name))}
    end
  end

  def from_name(other) do
    {:error, %Color.InvalidColorError{value: other, reason: "expected a color name"}}
  end

  defp name_alpha(name) do
    if Color.CSS.Names.normalize(name) == "transparent" do
      0.0
    end
  end

  defp hex_like?(string) do
    byte_size(string) in @hex_lengths and hex_digits?(string)
  end

  defp hex_digits?(string) do
    String.match?(string, ~r/\A[0-9a-fA-F]+\z/)
  end

  # The digits are checked before they are taken apart, so a character
  # of more than one byte, or a sign, is never read as part of a byte.
  defp parse_hex(hex) do
    cond do
      String.length(hex) not in @hex_lengths ->
        {:error, %Color.InvalidHexError{hex: hex, reason: :bad_length}}

      not hex_digits?(hex) ->
        {:error, %Color.InvalidHexError{hex: hex, reason: :bad_byte}}

      true ->
        {:ok, from_hex_digits(hex)}
    end
  end

  defp from_hex_digits(<<r::binary-1, g::binary-1, b::binary-1>>) do
    from_hex_digits(r <> r <> g <> g <> b <> b)
  end

  defp from_hex_digits(<<r::binary-1, g::binary-1, b::binary-1, a::binary-1>>) do
    from_hex_digits(r <> r <> g <> g <> b <> b <> a <> a)
  end

  defp from_hex_digits(<<r::binary-2, g::binary-2, b::binary-2>>) do
    unscale255({hex_byte(r), hex_byte(g), hex_byte(b)})
  end

  defp from_hex_digits(<<rgb::binary-6, a::binary-2>>) do
    %{from_hex_digits(rgb) | alpha: hex_byte(a) / 255}
  end

  defp hex_byte(digits) do
    String.to_integer(digits, 16)
  end

  @doc """
  Formats an sRGB color as a CSS hex string.

  Channels are clamped to `[0, 1]` and rounded to 8 bits. If the alpha
  channel is `nil` or `1.0`, a six-digit `#RRGGBB` is produced.
  Otherwise an eight-digit `#RRGGBBAA` is produced.

  ### Arguments

  * `srgb` is a `Color.SRGB` struct.

  ### Returns

  * A lowercase hex string starting with `#`.

  ### Examples

      iex> Color.SRGB.to_hex(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0})
      "#ff0000"

      iex> Color.SRGB.to_hex(%Color.SRGB{r: 1.0, g: 0.5333333, b: 0.0})
      "#ff8800"

      iex> Color.SRGB.to_hex(%Color.SRGB{r: 1.0, g: 0.0, b: 0.0, alpha: 0.5})
      "#ff000080"

  """
  @spec to_hex(t()) :: String.t()
  def to_hex(%__MODULE__{r: r, g: g, b: b, alpha: alpha}) do
    {r8, g8, b8} = {clamp_byte(r), clamp_byte(g), clamp_byte(b)}

    case alpha do
      nil -> "#" <> hex2(r8) <> hex2(g8) <> hex2(b8)
      1.0 -> "#" <> hex2(r8) <> hex2(g8) <> hex2(b8)
      a -> "#" <> hex2(r8) <> hex2(g8) <> hex2(b8) <> hex2(clamp_byte(a))
    end
  end

  # Rounding to nine places first absorbs the floating-point error a
  # conversion through XYZ leaves, so a channel at exactly half a
  # level (a 50% gray is 127.5) rounds up as a browser rounds it.
  defp clamp_byte(v) do
    v
    |> max(0.0)
    |> min(1.0)
    |> Kernel.*(255.0)
    |> Float.round(9)
    |> round()
  end

  defp hex2(n) do
    n
    |> Integer.to_string(16)
    |> String.downcase()
    |> String.pad_leading(2, "0")
  end
end
