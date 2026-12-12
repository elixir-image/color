defmodule Color.ICC.Profile do
  @moduledoc """
  Reader for ICC v2 / v4 **matrix profiles** — the form used by
  `sRGB IEC61966-2.1.icc`, `Display P3.icc`, `AdobeRGB1998.icc`, and
  most camera and scanner profiles — and for **gray** and **CMYK
  profiles**.

  This is intentionally a small subset of the ICC specification:

  * Only profiles with the **RGB**, **GRAY** or **CMYK** colour space
    and the **XYZ** or **Lab** profile connection space are supported.

  * RGB profiles are read from the matrix-TRC tag set: `rXYZ`, `gXYZ`,
    `bXYZ`, `rTRC`, `gTRC` and `bTRC`. Gray ones are read from `kTRC`.

  * `curv` (LUT) and `para` (parametric, types 0–4) tone response
    curves are both supported.

  * Profiles that convert with `mft1` or `mft2` tables, as nearly all
    CMYK profiles do, are read from their relative colorimetric tables
    (`A2B1` and `B2A1`), or from `A2B0` and `B2A0` when they have none.

  * Tables of the newer `mAB ` and `mBA ` kinds are not supported. A
    profile that has them and a matrix too is read from its matrix, and
    one that has no matrix is an error. Pass it through `lcms2` via a
    NIF if you need it.

  ## Workflow

      {:ok, profile} = Color.ICC.Profile.load("/path/to/sRGB Profile.icc")
      profile.description           # "sRGB IEC61966-2.1"
      profile.white_point           # {0.9642, 1.0, 0.8249}  (PCS, D50)
      profile.matrix                # 3x3 column-XYZ list
      profile.trc.r                 # {:gamma, 2.2}, {:lut, list} or {:parametric, type, params}

  Once loaded, a profile can be applied to encoded RGB values:

      Color.ICC.Profile.to_xyz(profile, {0.5, 0.5, 0.5})
      # => {x, y, z} in the PCS (D50)

      Color.ICC.Profile.from_xyz(profile, {0.9642, 1.0, 0.8249})
      # => {1.0, 1.0, 1.0}

  To get the values for a color of any kind, such as a CSS name or a
  `Color.Lab` struct, use `from_color/2`:

      Color.ICC.Profile.from_color(profile, :red)
      # => {:ok, [1.0, 0.0, 0.0]}

  `srgb?/1` tells whether a profile is sRGB in effect, so that its
  values can be used as sRGB as they are.

  A gray profile has one channel, so its colors are tuples and lists
  of one value, its `:matrix` is `nil` and its curve is `profile.trc.k`:

      Color.ICC.Profile.to_xyz(gray_profile, {0.5})
      # => {x, y, z}

  A CMYK profile has four, where `1.0` is full ink:

      Color.ICC.Profile.from_color(cmyk_profile, :red)
      # => {:ok, [c, m, y, k]}

  A profile that converts with tables has them in its `:tables`, and
  its `:matrix` and `:trc` are `nil`.

  The PCS for these profiles is always D50 / 2° observer; this
  module emits raw XYZ in that frame and `to_xyz/2` and `from_xyz/2`
  leave any chromatic adaptation to the caller (`Color.XYZ.adapt/3`).

  """

  alias Color.ICC.Table

  defstruct [
    :version,
    :class,
    :colour_space,
    :pcs,
    :description,
    :white_point,
    :matrix,
    :trc,
    :tables
  ]

  @type t :: %__MODULE__{
          version: String.t(),
          class: atom() | {:unknown, binary()},
          colour_space: atom(),
          pcs: atom(),
          description: String.t(),
          white_point: {float(), float(), float()},
          matrix: [list()] | nil,
          trc: %{r: trc(), g: trc(), b: trc()} | %{k: trc()} | nil,
          tables: %{to_xyz: struct(), from_xyz: struct()} | nil
        }

  @typedoc "The value of each channel: three for RGB, one for gray, four for CMYK."
  @type channels ::
          {number(), number(), number()}
          | {number()}
          | {number(), number(), number(), number()}

  @typedoc "A tone response curve."
  @type trc ::
          {:gamma, float()}
          | {:lut, [float()]}
          | {:parametric, atom(), [float()]}

  @matrix_tags ["rXYZ", "gXYZ", "bXYZ", "rTRC", "gTRC", "bTRC"]

  # What littleCMS accepts, so that a profile this module reads is one
  # other software reads too: the newest version of the format, where
  # 0x40 is the `.4` of 4.4, the device classes, with the zeros some old
  # software writes, and the number of tags.
  @newest_version {4, 0x40}
  @device_classes ["scnr", "mntr", "prtr", "link", "spac", "abst", "nmcl", <<0::32>>]
  @max_tags 100

  # The number of channels of each colour space a profile can have.
  @channel_counts %{rgb: 3, grey: 1, cmyk: 4}

  # The tables for relative colorimetric conversion, and the ones to use
  # when a profile has none for it.
  @to_xyz_tags ["A2B1", "A2B0"]
  @from_xyz_tags ["B2A1", "B2A0"]

  # The PCS white, D50. It is also the white point of a profile with no
  # readable `wtpt` tag.
  @d50 {0.9642, 1.0, 0.8249}

  # The name and the number of parameters of each parametric curve type.
  @parametric_curves %{
    0 => {:gamma, 1},
    1 => {:cie122_1996, 3},
    2 => {:iec61966_3, 4},
    3 => {:iec61966_2_1, 5},
    4 => {:extended, 7}
  }

  # A matrix with a smaller determinant has no useful inverse. This is
  # the limit littleCMS uses.
  @min_determinant 1.0e-4

  # Linear sRGB to XYZ, adapted to D50, as rows.
  @srgb_matrix [
    [0.4360747, 0.3850649, 0.1430804],
    [0.2225045, 0.7168786, 0.0606169],
    [0.0139322, 0.0971045, 0.7141733]
  ]

  # Every 8-bit sRGB value as a unit float, with the linear light of it.
  @srgb_values for byte <- 0..255,
                   do: {byte / 255, Color.Conversion.Lindbloom.srgb_inverse_compand(byte / 255)}

  # How far `srgb?/1` lets a value move: one 8-bit step.
  @srgb_tolerance 1 / 255

  # What `power/2` returns for a result too large for a float, and the
  # natural logarithm of it.
  @max_power 1.0e100
  @max_power_log :math.log(@max_power)

  @doc """
  Loads an ICC RGB, gray or CMYK profile from the filesystem.

  ### Arguments

  * `path` is a binary file path.

  ### Returns

  * `{:ok, %Color.ICC.Profile{}}` on success, or

  * `{:error, %File.Error{}}` if the file cannot be read, or

  * `{:error, %Color.ICC.ParseError{}}` if it is not a profile this
    module supports.

  ### Example

      iex> {:error, %File.Error{reason: :enoent}} = Color.ICC.Profile.load("no/such/profile.icc")

  """
  @spec load(Path.t()) :: {:ok, t()} | {:error, Exception.t()}
  def load(path) when is_binary(path) do
    case File.read(path) do
      {:ok, binary} -> parse(binary)
      {:error, posix} -> {:error, %File.Error{reason: posix, action: "read", path: path}}
    end
  end

  def load(other) do
    {:error,
     %Color.InvalidArgumentError{argument: :path, value: other, valid: "a file path string"}}
  end

  @doc """
  Parses an ICC profile from a binary already in memory.

  ### Arguments

  * `binary` is the full profile bytes.

  ### Returns

  * `{:ok, %Color.ICC.Profile{}}` on success. A description that is
    missing or damaged is `""`, and a white point that is missing or
    damaged is D50. Neither is used to convert colors, or

  * `{:error, %Color.ICC.ParseError{}}` when the bytes are not a
    profile this module supports, or the profile is cut short or
    damaged.

  ### Example

      iex> Color.ICC.Profile.parse(<<0, 1, 2>>)
      {:error, %Color.ICC.ParseError{reason: :too_short, details: nil}}

  """
  @spec parse(binary()) :: {:ok, t()} | {:error, Exception.t()}
  def parse(binary) when is_binary(binary) and byte_size(binary) >= 128 do
    with {:ok, header} <- parse_header(binary),
         {:ok, tags} <- parse_tag_table(binary),
         {:ok, model} <- read_model(binary, header, tags) do
      {:ok,
       struct!(model,
         version: header.version,
         class: header.class,
         colour_space: header.colour_space,
         pcs: header.pcs,
         description: read_description(binary, tags),
         white_point: read_white_point(binary, tags)
       )}
    end
  end

  def parse(_) do
    {:error, %Color.ICC.ParseError{reason: :too_short}}
  end

  @doc """
  Converts encoded RGB, gray or CMYK values in the profile's colour
  space to PCS XYZ (D50).

  ### Arguments

  * `profile` is a `Color.ICC.Profile` struct.

  * `channels` is an `{r, g, b}` tuple of unit floats `[0, 1]`, or a
    `{gray}` tuple for a gray profile or a `{c, m, y, k}` one for a
    CMYK profile.

  ### Returns

  * An `{x, y, z}` tuple of floats in the PCS (D50, 2° observer).
    It is XYZ for a profile with a Lab PCS too.

  ### Example

  A profile with an identity matrix and a gamma of 2.0 squares each
  channel:

      iex> profile = %Color.ICC.Profile{
      ...>   matrix: [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]],
      ...>   trc: %{r: {:gamma, 2.0}, g: {:gamma, 2.0}, b: {:gamma, 2.0}}
      ...> }
      iex> Color.ICC.Profile.to_xyz(profile, {0.5, 0.5, 0.5})
      {0.25, 0.25, 0.25}

  """
  @spec to_xyz(t(), channels()) :: {float(), float(), float()}
  def to_xyz(%__MODULE__{tables: %{to_xyz: table}, pcs: pcs}, channels) do
    Table.to_xyz(table, Tuple.to_list(channels), pcs)
  end

  def to_xyz(%__MODULE__{trc: %{k: curve}, pcs: pcs}, {gray}) do
    level = apply_trc(curve, gray)

    # The curve gives the lightness for a Lab PCS, the luminance for XYZ.
    if pcs == :lab do
      Color.Conversion.Lindbloom.lab_to_xyz({100.0 * level, 0.0, 0.0}, @d50)
    else
      {x, y, z} = @d50
      {x * level, y * level, z * level}
    end
  end

  def to_xyz(%__MODULE__{trc: trc, matrix: m}, {r, g, b}) do
    rl = apply_trc(trc.r, r)
    gl = apply_trc(trc.g, g)
    bl = apply_trc(trc.b, b)

    [[m11, m12, m13], [m21, m22, m23], [m31, m32, m33]] = m

    {
      m11 * rl + m12 * gl + m13 * bl,
      m21 * rl + m22 * gl + m23 * bl,
      m31 * rl + m32 * gl + m33 * bl
    }
  end

  @doc """
  Converts a PCS (D50) XYZ triple back to encoded RGB, gray or CMYK
  in the profile's colour space.

  ### Arguments

  * `profile` is a `Color.ICC.Profile` struct.

  * `xyz` is an `{x, y, z}` tuple in the PCS (D50, 2° observer).

  ### Returns

  * An `{r, g, b}` tuple of unit floats, a `{gray}` tuple from the
    luminance alone for a gray profile, or a `{c, m, y, k}` tuple for
    a CMYK profile. Those of a matrix or gray profile may be outside
    `[0, 1]` for out-of-gamut inputs; clip or gamut-map separately.

  ### Example

      iex> profile = %Color.ICC.Profile{
      ...>   matrix: [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]],
      ...>   trc: %{r: {:gamma, 2.0}, g: {:gamma, 2.0}, b: {:gamma, 2.0}}
      ...> }
      iex> Color.ICC.Profile.from_xyz(profile, {0.25, 0.25, 0.25})
      {0.5, 0.5, 0.5}

  """
  @spec from_xyz(t(), {number(), number(), number()}) ::
          {float(), float(), float()} | {float()} | {float(), float(), float(), float()}
  def from_xyz(%__MODULE__{tables: %{from_xyz: table}, pcs: pcs}, xyz) do
    table
    |> Table.from_xyz(xyz, pcs)
    |> List.to_tuple()
  end

  def from_xyz(%__MODULE__{trc: %{k: curve}, pcs: pcs}, {_x, y, _z} = xyz) do
    level =
      if pcs == :lab do
        {l, _a, _b} = Color.Conversion.Lindbloom.xyz_to_lab(xyz, @d50)
        l / 100
      else
        y
      end

    {apply_inverse_trc(curve, level)}
  end

  def from_xyz(%__MODULE__{trc: trc, matrix: m}, {x, y, z}) do
    inv = Color.Conversion.Lindbloom.invert3(m)
    [[i11, i12, i13], [i21, i22, i23], [i31, i32, i33]] = inv

    rl = i11 * x + i12 * y + i13 * z
    gl = i21 * x + i22 * y + i23 * z
    bl = i31 * x + i32 * y + i33 * z

    {
      apply_inverse_trc(trc.r, rl),
      apply_inverse_trc(trc.g, gl),
      apply_inverse_trc(trc.b, bl)
    }
  end

  @doc """
  Converts a color to the values of the profile's channels.

  Use this to write a color into an image that has an embedded
  profile. The conversion is relative colorimetric: the color is
  adapted from its own reference white to the profile's, so white is
  white in every profile. It goes through XYZ and not sRGB, so a
  Display P3 color keeps its gamut in a Display P3 profile.

  ### Arguments

  * `profile` is a `Color.ICC.Profile` struct from `load/1` or
    `parse/1`.

  * `color` is any supported color struct or input accepted by
    `Color.new/1`, such as `:red`, `"#ff0000"` or `[255, 0, 0]`. A
    list of numbers is sRGB, and a `Color.CMYK` struct is a color like
    any other, not the inks of a CMYK profile.

  ### Returns

  * `{:ok, [r, g, b]}`, `{:ok, [gray]}` for a gray profile, or
    `{:ok, [c, m, y, k]}` for a CMYK profile, where each value is a
    float in `[0.0, 1.0]`. A color outside the gamut of a matrix or
    gray profile is clipped channel by channel, and the tables of any
    other profile say what it becomes. The alpha of a color is not
    included, or

  * `{:error, %Color.InvalidArgumentError{}}` when `profile` is not a
    profile that `parse/1` returned, or

  * `{:error, exception}` when `color` cannot be parsed or converted.

  ### Example

  The profile here has the primaries and the curve of Display P3:

      iex> curve = {:parametric, :iec61966_2_1, [2.4, 0.94787, 0.05213, 0.0774, 0.04045]}
      iex> profile = %Color.ICC.Profile{
      ...>   matrix: [[0.51512, 0.29198, 0.15710], [0.24120, 0.69225, 0.06657], [-0.00105, 0.04189, 0.78407]],
      ...>   trc: %{r: curve, g: curve, b: curve}
      ...> }
      iex> {:ok, values} = Color.ICC.Profile.from_color(profile, [200, 50, 20])
      iex> Enum.map(values, &round(&1 * 255))
      [184, 63, 37]

  """
  @spec from_color(t(), Color.input()) :: {:ok, [float()]} | {:error, Exception.t()}
  def from_color(profile, color) do
    with :ok <- check_profile(profile),
         {:ok, color} <- Color.new(color),
         {:ok, xyz} <- Color.to_xyz(color),
         {:ok, pcs} <- Color.XYZ.adapt(xyz, :D50) do
      values =
        profile
        |> from_xyz({pcs.x, pcs.y, pcs.z})
        |> Tuple.to_list()
        |> Enum.map(&clip/1)

      {:ok, values}
    end
  end

  @doc """
  Returns whether a profile is sRGB in effect.

  Many profiles are sRGB under another name, and some that have sRGB
  in their name are not. This compares what the profile does: it is
  sRGB when no 8-bit sRGB color changes by more than 1 in 255 in any
  channel when `from_color/2` converts it. Every color is covered, at
  the cost of 256 values for each channel.

  ### Arguments

  * `profile` is a `Color.ICC.Profile` struct from `load/1` or
    `parse/1`.

  ### Returns

  * `true` or `false`. It is `false` for a gray or CMYK profile, for
    one that converts with tables, and for anything that is not a
    profile.

  ### Examples

      iex> curve = {:parametric, :iec61966_2_1, [2.4, 0.94787, 0.05213, 0.0774, 0.04045]}
      iex> srgb = %Color.ICC.Profile{
      ...>   matrix: [[0.43604, 0.3851, 0.14307], [0.22244, 0.71693, 0.06062], [0.0139, 0.09708, 0.71393]],
      ...>   trc: %{r: curve, g: curve, b: curve}
      ...> }
      iex> Color.ICC.Profile.srgb?(srgb)
      true
      iex> Color.ICC.Profile.srgb?(%{srgb | trc: %{srgb.trc | b: {:gamma, 1.8}}})
      false

  """
  @spec srgb?(term()) :: boolean()
  def srgb?(%__MODULE__{
        matrix: [[_, _, _], [_, _, _], [_, _, _]] = matrix,
        trc: %{r: r_trc, g: g_trc, b: b_trc}
      }) do
    [r_row, g_row, b_row] = Color.Conversion.Lindbloom.invert3(matrix)
    [r, g, b] = Enum.zip_with(@srgb_matrix, & &1)

    srgb_channel?(r_trc, dot(r_row, r), dot(r_row, g), dot(r_row, b)) and
      srgb_channel?(g_trc, dot(g_row, g), dot(g_row, r), dot(g_row, b)) and
      srgb_channel?(b_trc, dot(b_row, b), dot(b_row, r), dot(b_row, g))
  end

  def srgb?(_other) do
    false
  end

  # A linear channel of the profile is `own` times the same channel of
  # sRGB plus a share of each of the other two, which are each between 0
  # and 1. So for one value of the channel the result lies between two
  # extremes, and as the curve rises, checking those checks all of it.
  defp srgb_channel?(trc, own, share_1, share_2) do
    trc = indexed(trc)
    lowest = min(share_1, 0.0) + min(share_2, 0.0)
    highest = max(share_1, 0.0) + max(share_2, 0.0)

    Enum.all?(@srgb_values, fn {value, linear} ->
      unmoved?(trc, own * linear + lowest, value) and
        unmoved?(trc, own * linear + highest, value)
    end)
  end

  defp unmoved?(trc, linear, value) do
    abs(clip(apply_inverse_trc(trc, linear)) - value) <= @srgb_tolerance
  end

  defp dot([a, b, c], [x, y, z]) do
    a * x + b * y + c * z
  end

  defp check_profile(%__MODULE__{tables: %{from_xyz: _}}) do
    :ok
  end

  defp check_profile(%__MODULE__{trc: %{k: _}}) do
    :ok
  end

  defp check_profile(%__MODULE__{
         matrix: [[_, _, _], [_, _, _], [_, _, _]],
         trc: %{r: _, g: _, b: _}
       }) do
    :ok
  end

  defp check_profile(other) do
    {:error,
     %Color.InvalidArgumentError{
       argument: :profile,
       value: other,
       valid: "a Color.ICC.Profile that parse/1 or load/1 returned"
     }}
  end

  defp clip(value) do
    min(1.0, max(0.0, value))
  end

  # ----- header ---------------------------------------------------------

  defp parse_header(<<
         _profile_size::32,
         _cmm::4-bytes,
         major::8,
         minor::8,
         _bug_fix::16,
         class::4-bytes,
         colour_space::4-bytes,
         pcs::4-bytes,
         _date::12-bytes,
         "acsp",
         _rest::binary
       >>)
       when {major, minor} <= @newest_version and class in @device_classes do
    {:ok,
     %{
       # The minor version is the upper half of its byte, and the lower
       # half is the bug fix release.
       version: "#{major}.#{div(minor, 16)}",
       class: profile_class(class),
       colour_space: colour_space_atom(colour_space),
       pcs: colour_space_atom(pcs)
     }}
  end

  defp parse_header(_) do
    {:error, %Color.ICC.ParseError{reason: :bad_header}}
  end

  defp profile_class("scnr") do
    :input
  end

  defp profile_class("mntr") do
    :display
  end

  defp profile_class("prtr") do
    :output
  end

  defp profile_class("link") do
    :device_link
  end

  defp profile_class("spac") do
    :colour_space
  end

  defp profile_class("abst") do
    :abstract
  end

  defp profile_class("nmcl") do
    :named_colour
  end

  defp profile_class(other) do
    {:unknown, other}
  end

  defp colour_space_atom("RGB ") do
    :rgb
  end

  defp colour_space_atom("CMYK") do
    :cmyk
  end

  defp colour_space_atom("GRAY") do
    :grey
  end

  defp colour_space_atom("XYZ ") do
    :xyz
  end

  defp colour_space_atom("Lab ") do
    :lab
  end

  defp colour_space_atom("YCbr") do
    :ycbcr
  end

  defp colour_space_atom(other) do
    {:unknown, other}
  end

  # ----- tag table ------------------------------------------------------

  defp parse_tag_table(<<profile_size::32, _::124-bytes, count::32, rest::binary>> = binary)
       when count in 1..@max_tags do
    parse_tags(rest, count, min(profile_size, byte_size(binary)), %{})
  end

  defp parse_tag_table(<<_::128-bytes, count::32, _rest::binary>>) when count > @max_tags do
    {:error, %Color.ICC.ParseError{reason: :bad_tag_table}}
  end

  defp parse_tag_table(_) do
    {:error, %Color.ICC.ParseError{reason: :no_tag_table}}
  end

  defp parse_tags(_rest, 0, _profile_size, tags) do
    {:ok, tags}
  end

  # A tag that is empty or lies outside the profile is the same as none.
  defp parse_tags(
         <<_sig::4-bytes, offset::32, size::32, rest::binary>>,
         count,
         profile_size,
         tags
       )
       when offset == 0 or size == 0 or offset + size > profile_size do
    parse_tags(rest, count - 1, profile_size, tags)
  end

  defp parse_tags(<<sig::4-bytes, _::64, _rest::binary>>, _count, _profile_size, tags)
       when is_map_key(tags, sig) do
    {:error, %Color.ICC.ParseError{reason: :bad_tag_table, details: sig}}
  end

  defp parse_tags(<<sig::4-bytes, offset::32, size::32, rest::binary>>, count, profile_size, tags) do
    parse_tags(rest, count - 1, profile_size, Map.put(tags, sig, {offset, size}))
  end

  defp parse_tags(_rest, _count, _profile_size, _tags) do
    {:error, %Color.ICC.ParseError{reason: :truncated_tag_table}}
  end

  # ----- profile assembly -----------------------------------------------

  # These are not the profiles of a device, or a working space, and have
  # no channels to convert a color to.
  defp read_model(_binary, %{class: class} = header, _tags)
       when class in [:device_link, :abstract, :named_colour] do
    unsupported(header)
  end

  # A profile that has tables is converted with them, as the ICC
  # specifies, and one that has none with its curves and matrix.
  defp read_model(binary, %{colour_space: space, pcs: pcs} = header, tags)
       when space in [:rgb, :grey, :cmyk] and pcs in [:xyz, :lab] do
    to_xyz = first_tag(binary, tags, @to_xyz_tags)
    from_xyz = first_tag(binary, tags, @from_xyz_tags)

    if Table.table?(to_xyz) and Table.table?(from_xyz) do
      read_tables(to_xyz, from_xyz, @channel_counts[space])
    else
      read_curves(binary, header, tags)
    end
  end

  defp read_model(_binary, header, _tags) do
    unsupported(header)
  end

  defp first_tag(binary, tags, names) do
    name = Enum.find(names, &Map.has_key?(tags, &1))
    tag_data(binary, tags[name])
  end

  defp read_tables(to_xyz, from_xyz, channels) do
    with {:ok, to_xyz} <- Table.read(to_xyz, channels, 3),
         {:ok, from_xyz} <- Table.read(from_xyz, 3, channels) do
      {:ok, %__MODULE__{tables: %{to_xyz: to_xyz, from_xyz: from_xyz}}}
    end
  end

  defp read_curves(binary, %{colour_space: :grey}, tags) do
    with :ok <- check_tags(tags, ["kTRC"]),
         {:ok, curve} <- read_trc(binary, tags["kTRC"]) do
      {:ok, %__MODULE__{trc: %{k: curve}}}
    end
  end

  # A profile with tables of a kind that cannot be read has none of the
  # matrix tags. It is not a damaged matrix profile.
  defp read_curves(binary, %{colour_space: :rgb, pcs: :xyz} = header, tags) do
    if Enum.any?(["A2B0", "B2A0"], &Map.has_key?(tags, &1)) and not Map.has_key?(tags, "rXYZ") do
      unsupported(header)
    else
      read_matrix(binary, tags)
    end
  end

  defp read_curves(_binary, header, _tags) do
    unsupported(header)
  end

  defp read_matrix(binary, tags) do
    with :ok <- check_tags(tags, @matrix_tags),
         {:ok, r_xyz} <- read_xyz(binary, tags["rXYZ"]),
         {:ok, g_xyz} <- read_xyz(binary, tags["gXYZ"]),
         {:ok, b_xyz} <- read_xyz(binary, tags["bXYZ"]),
         {:ok, r_trc} <- read_trc(binary, tags["rTRC"]),
         {:ok, g_trc} <- read_trc(binary, tags["gTRC"]),
         {:ok, b_trc} <- read_trc(binary, tags["bTRC"]),
         {:ok, matrix} <- build_matrix(r_xyz, g_xyz, b_xyz) do
      {:ok, %__MODULE__{matrix: matrix, trc: %{r: r_trc, g: g_trc, b: b_trc}}}
    end
  end

  defp check_tags(tags, required) do
    missing = Enum.find(required, &(not Map.has_key?(tags, &1)))

    if is_nil(missing) do
      :ok
    else
      {:error, %Color.ICC.ParseError{reason: :missing_tag, details: missing}}
    end
  end

  defp unsupported(header) do
    {:error, %Color.ICC.ParseError{reason: :unsupported_profile, details: header}}
  end

  # The determinant is the one `Color.Conversion.Lindbloom.invert3/1`
  # divides by.
  defp build_matrix({rx, ry, rz}, {gx, gy, gz}, {bx, by, bz}) do
    determinant =
      rx * (gy * bz - by * gz) - gx * (ry * bz - by * rz) + bx * (ry * gz - gy * rz)

    if abs(determinant) < @min_determinant do
      {:error, %Color.ICC.ParseError{reason: :singular_matrix}}
    else
      {:ok, [[rx, gx, bx], [ry, gy, by], [rz, gz, bz]]}
    end
  end

  defp read_white_point(binary, tags) do
    case read_xyz(binary, tags["wtpt"]) do
      {:ok, white_point} -> white_point
      {:error, _exception} -> @d50
    end
  end

  # ----- tag readers ----------------------------------------------------

  # The bytes of a tag, or none for an absent tag and for one that does
  # not lie inside the profile. The offset and size come from the file.
  defp tag_data(binary, {offset, size}) when offset + size <= byte_size(binary) do
    binary_part(binary, offset, size)
  end

  defp tag_data(_binary, _location) do
    <<>>
  end

  defp read_xyz(binary, location) do
    case tag_data(binary, location) do
      <<"XYZ ", 0::32, x::32-signed, y::32-signed, z::32-signed, _rest::binary>> ->
        {:ok, {s15_fixed_16(x), s15_fixed_16(y), s15_fixed_16(z)}}

      _ ->
        {:error, %Color.ICC.ParseError{reason: :bad_xyz_tag}}
    end
  end

  defp read_trc(binary, location) do
    case tag_data(binary, location) do
      <<"curv", 0::32, count::32, rest::binary>> ->
        read_curve(count, rest)

      <<"para", 0::32, type::16, _reserved::16, rest::binary>> ->
        read_parametric(type, rest)

      _ ->
        bad_trc_tag()
    end
  end

  defp read_curve(0, _rest) do
    {:ok, {:gamma, 1.0}}
  end

  # A single entry is a u8Fixed8Number gamma.
  defp read_curve(1, <<gamma_u8::16, _::binary>>) when gamma_u8 > 0 do
    {:ok, {:gamma, gamma_u8 / 256.0}}
  end

  defp read_curve(count, rest) when count > 1 and count * 2 <= byte_size(rest) do
    [first | _] = entries = for <<v::16 <- binary_part(rest, 0, count * 2)>>, do: v / 65_535.0

    # As for a parametric curve, one that does not rise has no inverse.
    if List.last(entries) > first do
      {:ok, {:lut, entries}}
    else
      bad_trc_tag()
    end
  end

  defp read_curve(_count, _rest) do
    bad_trc_tag()
  end

  defp read_parametric(type, rest) do
    case @parametric_curves do
      %{^type => {name, count}} when count * 4 <= byte_size(rest) ->
        params = for <<v::32-signed <- binary_part(rest, 0, count * 4)>>, do: s15_fixed_16(v)
        parametric_curve(name, params)

      _ ->
        bad_trc_tag()
    end
  end

  # A curve with a gamma, or a factor `a` for its input, of zero or less
  # does not rise, so it has no inverse.
  defp parametric_curve(_name, [gamma | _]) when gamma <= 0 do
    bad_trc_tag()
  end

  defp parametric_curve(_name, [_gamma, a | _]) when a <= 0 do
    bad_trc_tag()
  end

  defp parametric_curve(name, params) do
    {:ok, {:parametric, name, params}}
  end

  defp bad_trc_tag do
    {:error, %Color.ICC.ParseError{reason: :bad_trc_tag}}
  end

  defp read_description(binary, tags) do
    case tag_data(binary, tags["desc"]) do
      # First record: lang(2) country(2) length(4) offset(4 — relative to start of tag)
      <<"mluc", 0::32, records::32, _record_size::32, _lang::16, _country::16, length::32,
        offset::32, _::binary>> = tag
      when records > 0 ->
        tag
        |> tag_data({offset, length})
        |> :unicode.characters_to_binary({:utf16, :big})
        |> valid_text()

      <<"desc", 0::32, length::32, rest::binary>> ->
        # ASCII description
        rest
        |> tag_data({0, max(length - 1, 0)})
        |> valid_text()

      _ ->
        ""
    end
  end

  # `:unicode.characters_to_binary/2` returns a tuple for invalid text.
  defp valid_text(text) do
    if is_binary(text) and String.valid?(text) do
      text
    else
      ""
    end
  end

  # ----- TRC application ------------------------------------------------

  # A table curve is a list in the struct. A tuple can be searched, and
  # making one costs about the same as walking the list once.
  defp indexed({:lut, [_, _ | _] = entries}) do
    {:table, List.to_tuple(entries)}
  end

  defp indexed(trc) do
    trc
  end

  defp apply_trc({:gamma, gamma}, v) do
    power(v, gamma)
  end

  defp apply_trc({:lut, [single]}, v) do
    apply_trc({:gamma, single}, v)
  end

  defp apply_trc({:lut, _entries} = trc, v) do
    {:table, table} = indexed(trc)
    interpolate_table(table, v)
  end

  defp apply_trc({:parametric, :gamma, [g]}, v) do
    power(v, g)
  end

  defp apply_trc({:parametric, :cie122_1996, [g, a, b]}, v) do
    power(a * v + b, g)
  end

  defp apply_trc({:parametric, :iec61966_3, [g, a, b, c]}, v) do
    power(a * v + b, g) + c
  end

  defp apply_trc({:parametric, :iec61966_2_1, [g, a, b, c, d]}, v) do
    apply_trc({:parametric, :extended, [g, a, b, c, d, 0.0, 0.0]}, v)
  end

  defp apply_trc({:parametric, :extended, [g, a, b, c, d, e, f]}, v) do
    if v >= d do
      power(a * v + b, g) + e
    else
      c * v + f
    end
  end

  defp apply_inverse_trc({:gamma, gamma}, v) do
    power(v, 1 / gamma)
  end

  defp apply_inverse_trc({:lut, [single]}, v) do
    apply_inverse_trc({:gamma, single}, v)
  end

  defp apply_inverse_trc({:lut, _entries} = trc, v) do
    trc
    |> indexed()
    |> apply_inverse_trc(v)
  end

  defp apply_inverse_trc({:table, table}, v) do
    inverse_interpolate_table(table, v)
  end

  defp apply_inverse_trc({:parametric, :gamma, [g]}, v) do
    power(v, 1 / g)
  end

  defp apply_inverse_trc({:parametric, :cie122_1996, [g, a, b]}, v) do
    (power(v, 1 / g) - b) / a
  end

  defp apply_inverse_trc({:parametric, :iec61966_3, [g, a, b, c]}, v) do
    (power(v - c, 1 / g) - b) / a
  end

  defp apply_inverse_trc({:parametric, :iec61966_2_1, [g, a, b, c, d]}, v) do
    apply_inverse_trc({:parametric, :extended, [g, a, b, c, d, 0.0, 0.0]}, v)
  end

  defp apply_inverse_trc({:parametric, :extended, [g, a, b, c, d, e, f]}, v) do
    cond do
      v >= c * d + f -> (power(v - e, 1 / g) - b) / a
      c == 0 -> 0.0
      true -> (v - f) / c
    end
  end

  # A power curve is 0.0 for a negative value. The curves of a damaged
  # profile can also give a result too large for a float, which
  # `:math.pow/2` raises for.
  defp power(base, _exponent) when base <= 0 do
    0.0
  end

  defp power(base, exponent) do
    if exponent * :math.log(base) > @max_power_log do
      @max_power
    else
      :math.pow(base, exponent)
    end
  end

  defp interpolate_table(table, v) when v <= 0.0 do
    elem(table, 0)
  end

  defp interpolate_table(table, v) when v >= 1.0 do
    elem(table, tuple_size(table) - 1)
  end

  defp interpolate_table(table, v) do
    n = tuple_size(table) - 1
    pos = v * n
    lo = trunc(pos)
    hi = min(lo + 1, n)

    a = elem(table, lo)
    a + (elem(table, hi) - a) * (pos - lo)
  end

  # A curve can be flat at either end. A value on a flat end gives the
  # edge of it that is nearest the rest of the curve, so that a color just
  # inside the curve and one at its end have nearly the same result.
  defp inverse_interpolate_table(table, v) do
    n = tuple_size(table) - 1
    highest = elem(table, n)

    position =
      if v < highest do
        table_position(table, max(v, elem(table, 0)), n)
      else
        first_index(table, &(&1 >= highest), 0, n)
      end

    position / n
  end

  defp table_position(table, v, n) do
    i = first_index(table, &(&1 > v), 0, n)
    prev = elem(table, i - 1)
    i - 1 + (v - prev) / (elem(table, i) - prev)
  end

  # Binary search for the first entry the function is true for. It is
  # false for the entry at `low` and true for the one at `high`.
  defp first_index(_table, _fun, low, high) when high - low <= 1 do
    high
  end

  defp first_index(table, fun, low, high) do
    middle = div(low + high, 2)

    if fun.(elem(table, middle)) do
      first_index(table, fun, low, middle)
    else
      first_index(table, fun, middle, high)
    end
  end

  # s15Fixed16Number → float
  defp s15_fixed_16(int) do
    int / 65_536.0
  end
end
