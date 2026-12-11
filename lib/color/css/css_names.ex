defmodule Color.CSS.Names do
  @moduledoc """
  The 148 named colors defined by CSS Color Module Level 4, mapped to
  their 8-bit sRGB values.

  """

  @names %{
    "aliceblue" => {240, 248, 255},
    "antiquewhite" => {250, 235, 215},
    "aqua" => {0, 255, 255},
    "aquamarine" => {127, 255, 212},
    "azure" => {240, 255, 255},
    "beige" => {245, 245, 220},
    "bisque" => {255, 228, 196},
    "black" => {0, 0, 0},
    "blanchedalmond" => {255, 235, 205},
    "blue" => {0, 0, 255},
    "blueviolet" => {138, 43, 226},
    "brown" => {165, 42, 42},
    "burlywood" => {222, 184, 135},
    "cadetblue" => {95, 158, 160},
    "chartreuse" => {127, 255, 0},
    "chocolate" => {210, 105, 30},
    "coral" => {255, 127, 80},
    "cornflowerblue" => {100, 149, 237},
    "cornsilk" => {255, 248, 220},
    "crimson" => {220, 20, 60},
    "cyan" => {0, 255, 255},
    "darkblue" => {0, 0, 139},
    "darkcyan" => {0, 139, 139},
    "darkgoldenrod" => {184, 134, 11},
    "darkgray" => {169, 169, 169},
    "darkgrey" => {169, 169, 169},
    "darkgreen" => {0, 100, 0},
    "darkkhaki" => {189, 183, 107},
    "darkmagenta" => {139, 0, 139},
    "darkolivegreen" => {85, 107, 47},
    "darkorange" => {255, 140, 0},
    "darkorchid" => {153, 50, 204},
    "darkred" => {139, 0, 0},
    "darksalmon" => {233, 150, 122},
    "darkseagreen" => {143, 188, 143},
    "darkslateblue" => {72, 61, 139},
    "darkslategray" => {47, 79, 79},
    "darkslategrey" => {47, 79, 79},
    "darkturquoise" => {0, 206, 209},
    "darkviolet" => {148, 0, 211},
    "deeppink" => {255, 20, 147},
    "deepskyblue" => {0, 191, 255},
    "dimgray" => {105, 105, 105},
    "dimgrey" => {105, 105, 105},
    "dodgerblue" => {30, 144, 255},
    "firebrick" => {178, 34, 34},
    "floralwhite" => {255, 250, 240},
    "forestgreen" => {34, 139, 34},
    "fuchsia" => {255, 0, 255},
    "gainsboro" => {220, 220, 220},
    "ghostwhite" => {248, 248, 255},
    "gold" => {255, 215, 0},
    "goldenrod" => {218, 165, 32},
    "gray" => {128, 128, 128},
    "grey" => {128, 128, 128},
    "green" => {0, 128, 0},
    "greenyellow" => {173, 255, 47},
    "honeydew" => {240, 255, 240},
    "hotpink" => {255, 105, 180},
    "indianred" => {205, 92, 92},
    "indigo" => {75, 0, 130},
    "ivory" => {255, 255, 240},
    "khaki" => {240, 230, 140},
    "lavender" => {230, 230, 250},
    "lavenderblush" => {255, 240, 245},
    "lawngreen" => {124, 252, 0},
    "lemonchiffon" => {255, 250, 205},
    "lightblue" => {173, 216, 230},
    "lightcoral" => {240, 128, 128},
    "lightcyan" => {224, 255, 255},
    "lightgoldenrodyellow" => {250, 250, 210},
    "lightgray" => {211, 211, 211},
    "lightgrey" => {211, 211, 211},
    "lightgreen" => {144, 238, 144},
    "lightpink" => {255, 182, 193},
    "lightsalmon" => {255, 160, 122},
    "lightseagreen" => {32, 178, 170},
    "lightskyblue" => {135, 206, 250},
    "lightslategray" => {119, 136, 153},
    "lightslategrey" => {119, 136, 153},
    "lightsteelblue" => {176, 196, 222},
    "lightyellow" => {255, 255, 224},
    "lime" => {0, 255, 0},
    "limegreen" => {50, 205, 50},
    "linen" => {250, 240, 230},
    "magenta" => {255, 0, 255},
    "maroon" => {128, 0, 0},
    "mediumaquamarine" => {102, 205, 170},
    "mediumblue" => {0, 0, 205},
    "mediumorchid" => {186, 85, 211},
    "mediumpurple" => {147, 112, 219},
    "mediumseagreen" => {60, 179, 113},
    "mediumslateblue" => {123, 104, 238},
    "mediumspringgreen" => {0, 250, 154},
    "mediumturquoise" => {72, 209, 204},
    "mediumvioletred" => {199, 21, 133},
    "midnightblue" => {25, 25, 112},
    "mintcream" => {245, 255, 250},
    "mistyrose" => {255, 228, 225},
    "moccasin" => {255, 228, 181},
    "navajowhite" => {255, 222, 173},
    "navy" => {0, 0, 128},
    "oldlace" => {253, 245, 230},
    "olive" => {128, 128, 0},
    "olivedrab" => {107, 142, 35},
    "orange" => {255, 165, 0},
    "orangered" => {255, 69, 0},
    "orchid" => {218, 112, 214},
    "palegoldenrod" => {238, 232, 170},
    "palegreen" => {152, 251, 152},
    "paleturquoise" => {175, 238, 238},
    "palevioletred" => {219, 112, 147},
    "papayawhip" => {255, 239, 213},
    "peachpuff" => {255, 218, 185},
    "peru" => {205, 133, 63},
    "pink" => {255, 192, 203},
    "plum" => {221, 160, 221},
    "powderblue" => {176, 224, 230},
    "purple" => {128, 0, 128},
    "rebeccapurple" => {102, 51, 153},
    "red" => {255, 0, 0},
    "rosybrown" => {188, 143, 143},
    "royalblue" => {65, 105, 225},
    "saddlebrown" => {139, 69, 19},
    "salmon" => {250, 128, 114},
    "sandybrown" => {244, 164, 96},
    "seagreen" => {46, 139, 87},
    "seashell" => {255, 245, 238},
    "sienna" => {160, 82, 45},
    "silver" => {192, 192, 192},
    "skyblue" => {135, 206, 235},
    "slateblue" => {106, 90, 205},
    "slategray" => {112, 128, 144},
    "slategrey" => {112, 128, 144},
    "snow" => {255, 250, 250},
    "springgreen" => {0, 255, 127},
    "steelblue" => {70, 130, 180},
    "tan" => {210, 180, 140},
    "teal" => {0, 128, 128},
    "thistle" => {216, 191, 216},
    "tomato" => {255, 99, 71},
    "transparent" => {0, 0, 0},
    "turquoise" => {64, 224, 208},
    "violet" => {238, 130, 238},
    "wheat" => {245, 222, 179},
    "white" => {255, 255, 255},
    "whitesmoke" => {245, 245, 245},
    "yellow" => {255, 255, 0},
    "yellowgreen" => {154, 205, 50},

    # Non-standard additions used in sibling projects. Kept here for
    # drop-in compatibility with Image.Color's `additional_colors.csv`.
    "chromagreen" => {0, 177, 64},
    "chromablue" => {0, 71, 187}
  }

  @doc """
  Looks up a CSS named color and returns its 8-bit sRGB components.

  The lookup is case-insensitive, accepts strings or atoms, and
  ignores underscores, hyphens and whitespace in the name. So
  `"rebecca purple"`, `:rebecca_purple`, `"Rebecca-Purple"` and
  `"rebeccapurple"` all resolve to the same color. Both US and UK
  spellings (`gray` / `grey`) are supported. `"transparent"` maps to
  `(0, 0, 0)` — the alpha is the caller's concern.

  ### Arguments

  * `name` is a string or an atom.

  ### Returns

  * `{:ok, {r, g, b}}` with each channel in `0..255`.

  * `{:error, reason}` if the name is unknown.

  ### Examples

      iex> Color.CSS.Names.lookup("rebeccapurple")
      {:ok, {102, 51, 153}}

      iex> Color.CSS.Names.lookup("Red")
      {:ok, {255, 0, 0}}

      iex> Color.CSS.Names.lookup(:misty_rose)
      {:ok, {255, 228, 225}}

      iex> Color.CSS.Names.lookup("chroma green")
      {:ok, {0, 177, 64}}

  """
  @spec lookup(atom() | String.t()) ::
          {:ok, {0..255, 0..255, 0..255}} | {:error, Exception.t()}
  def lookup(name) when is_atom(name) do
    lookup(Atom.to_string(name))
  end

  def lookup(name) when is_binary(name) do
    case Map.fetch(@names, normalize(name)) do
      {:ok, rgb} -> {:ok, rgb}
      :error -> {:error, %Color.UnknownColorNameError{name: name}}
    end
  end

  @doc """
  Normalises a color-name string: lowercases and strips underscores,
  hyphens and whitespace. Exposed so callers can match on the
  canonical form.

  ### Arguments

  * `name` is a string.

  ### Returns

  * The normalised string.

  ### Examples

      iex> Color.CSS.Names.normalize("Misty Rose")
      "mistyrose"

      iex> Color.CSS.Names.normalize("rebecca-purple")
      "rebeccapurple"

  """
  @spec normalize(String.t()) :: String.t()
  def normalize(name) when is_binary(name) do
    name
    |> String.downcase()
    |> String.replace(["_", "-", " "], "")
  end

  @doc """
  Returns whether the given name is a known CSS color name.

  ### Arguments

  * `name` is a string or atom.

  ### Returns

  * A boolean.

  ### Examples

      iex> Color.CSS.Names.known?("red")
      true

      iex> Color.CSS.Names.known?(:misty_rose)
      true

      iex> Color.CSS.Names.known?("notacolor")
      false

  """
  @spec known?(atom() | String.t()) :: boolean()
  def known?(name) when is_atom(name) do
    known?(Atom.to_string(name))
  end

  def known?(name) when is_binary(name) do
    Map.has_key?(@names, normalize(name))
  end

  @doc """
  Finds the CSS named color that is perceptually closest to the given
  color using CIEDE2000.

  ### Arguments

  * `color` is anything accepted by `Color.new/1`.

  ### Returns

  * `{:ok, {name, %Color.SRGB{}, delta_e}}` on success.

  ### Example

      iex> {:ok, {name, _srgb, _de}} = Color.CSS.Names.nearest(%Color.SRGB{r: 1.0, g: 0.01, b: 0.0})
      iex> name
      "red"

  """
  @spec nearest(Color.input()) ::
          {:ok, {String.t(), Color.SRGB.t(), float()}} | {:error, Exception.t()}
  def nearest(input) do
    with {:ok, source} <- Color.new(input) do
      {name, rgb, de} =
        @names
        |> Enum.map(fn {name, rgb_tuple} ->
          srgb = Color.SRGB.unscale255(rgb_tuple)
          {name, srgb, Color.Distance.delta_e_2000(source, srgb)}
        end)
        |> Enum.min_by(fn {_, _, de} -> de end)

      {:ok, {name, rgb, de}}
    end
  end

  @doc """
  Returns the raw CSS-name → `{r, g, b}` map (0..255 bytes).

  ### Returns

  * A map from each lower-case CSS color name to its `{r, g, b}`
    bytes.

  ### Example

      iex> Map.fetch!(Color.CSS.Names.all(), "rebeccapurple")
      {102, 51, 153}

  """
  @spec all() :: %{String.t() => {0..255, 0..255, 0..255}}
  def all do
    @names
  end

  @doc """
  Returns the full list of CSS color name strings.

  ### Returns

  * A sorted list of strings.

  ### Example

      iex> Color.CSS.Names.names() |> Enum.take(3)
      ["aliceblue", "antiquewhite", "aqua"]

  """
  @spec names() :: [String.t()]
  def names do
    @names
    |> Map.keys()
    |> Enum.sort()
  end
end
