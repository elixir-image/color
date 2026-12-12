defmodule Color.ICC.ParseError do
  @moduledoc """
  Raised when `Color.ICC.Profile.load/1` or `parse/1` cannot interpret
  an ICC profile.

  Has fields:

  * `:reason` — a short atom describing the failure category:

    * `:too_short` — the binary is shorter than the 128-byte ICC
      header.

    * `:bad_header` — the header magic `acsp` is missing, the version
      is later than 4.4, or the device class is not a known one.

    * `:no_tag_table` — the tag count is zero or missing.

    * `:bad_tag_table` — there are more than 100 tags, or two with
      the same name.

    * `:truncated_tag_table` — the tag table is shorter than its
      declared count.

    * `:unsupported_profile` — the profile is structurally valid
      but is not one that this minimal reader supports: an RGB
      profile with a matrix, a gray profile, or an RGB, gray or CMYK
      profile with `mft1` or `mft2` tables.

    * `:missing_tag` — one of the required `rXYZ`, `gXYZ`, `bXYZ`,
      `rTRC`, `gTRC`, `bTRC` tags, or `kTRC` for a gray profile, is
      absent.

    * `:bad_xyz_tag`, `:bad_trc_tag` — a tag is the wrong type or
      length, lies outside the profile, or holds a curve with no
      inverse.

    * `:bad_table_tag` — a table is cut short, or has another number
      of channels than the profile.

    * `:singular_matrix` — the `rXYZ`, `gXYZ` and `bXYZ` tags form a
      matrix with no inverse.

  * `:details` — extra context (the missing tag name, the parsed
    header map, etc.).

  """

  defexception [:reason, :details]

  @impl true
  def exception(bindings) when is_list(bindings) do
    struct!(__MODULE__, bindings)
  end

  @impl true
  def message(%__MODULE__{reason: :too_short}) do
    "ICC profile is shorter than the 128-byte header"
  end

  def message(%__MODULE__{reason: :bad_header}) do
    "ICC profile header is malformed (no 'acsp' magic, a version later than 4.4 or an unknown device class)"
  end

  def message(%__MODULE__{reason: :no_tag_table}) do
    "ICC profile has no tag table"
  end

  def message(%__MODULE__{reason: :bad_tag_table}) do
    "ICC profile tag table has more than 100 tags, or two with the same name"
  end

  def message(%__MODULE__{reason: :truncated_tag_table}) do
    "ICC profile tag table is shorter than its declared count"
  end

  def message(%__MODULE__{reason: :unsupported_profile, details: details}) do
    "ICC profile is not an RGB matrix profile, a gray profile or one with mft1 or mft2 tables " <>
      "(got #{inspect(details)})"
  end

  def message(%__MODULE__{reason: :missing_tag, details: tag}) do
    "ICC profile is missing required tag #{inspect(tag)}"
  end

  def message(%__MODULE__{reason: :bad_xyz_tag}) do
    "ICC profile XYZ tag is malformed"
  end

  def message(%__MODULE__{reason: :bad_trc_tag}) do
    "ICC profile TRC tag is malformed"
  end

  def message(%__MODULE__{reason: :bad_table_tag}) do
    "ICC profile table is malformed"
  end

  def message(%__MODULE__{reason: :singular_matrix}) do
    "ICC profile primaries form a matrix that has no inverse"
  end

  def message(%__MODULE__{reason: reason}) do
    "ICC profile parse error: #{inspect(reason)}"
  end
end
