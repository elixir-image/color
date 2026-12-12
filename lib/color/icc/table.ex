defmodule Color.ICC.Table do
  @moduledoc false

  # Reads and applies the `mft1` (8-bit) and `mft2` (16-bit) tables that
  # CMYK, and some other, ICC profiles convert colors with: a matrix, a
  # curve for each input channel, a grid of output colors with one
  # dimension for each input channel, and a curve for each output channel.
  #
  # The values stay in the binary of the profile and are read from it as
  # needed. Every size is checked when the table is read, so that applying
  # a table cannot fail.

  alias Color.Conversion.Lindbloom

  defstruct [
    :bits,
    :inputs,
    :outputs,
    :grid,
    :matrix,
    :input_entries,
    :output_entries,
    :input_curves,
    :colors,
    :output_curves
  ]

  @type t :: %__MODULE__{
          bits: 8 | 16,
          inputs: pos_integer(),
          outputs: pos_integer(),
          grid: pos_integer(),
          matrix: [list()],
          input_entries: pos_integer(),
          output_entries: pos_integer(),
          input_curves: binary(),
          colors: binary(),
          output_curves: binary()
        }

  # The white of the profile connection space.
  @d50 {0.9642, 1.0, 0.8249}

  # XYZ is encoded as 1.0 = 0x8000 of 0xFFFF.
  @xyz_scale 32_768 / 65_535

  # Lab in 16 bits is encoded as 100 = 0xFF00 for L*, and 256 for each
  # unit of a* and b*. In 8 bits it is 100 = 0xFF, and 1 for each unit.
  @l_scale_16 65_280 / 65_535
  @ab_scale_16 256 / 65_535
  @ab_scale_8 1 / 255

  # Whether a tag is a table this module reads.
  @spec table?(binary()) :: boolean()
  def table?(<<type::4-bytes, _rest::binary>>) when type in ["mft1", "mft2"] do
    true
  end

  def table?(_tag) do
    false
  end

  # Reads the table in a tag. It is an error when the tag is cut short, or
  # does not have the number of channels its profile says.
  @spec read(binary(), pos_integer(), pos_integer()) :: {:ok, t()} | {:error, Exception.t()}
  def read(<<"mft1", 0::32, rest::binary>>, inputs, outputs) do
    with {:ok, table, values} <- read_header(rest, 8, inputs, outputs) do
      split(table, 256, 256, values)
    end
  end

  def read(<<"mft2", 0::32, rest::binary>>, inputs, outputs) do
    with {:ok, table, values} <- read_header(rest, 16, inputs, outputs) do
      read_entries(table, values)
    end
  end

  def read(_tag, _inputs, _outputs) do
    bad_table_tag()
  end

  # Converts the XYZ (D50) of a color to channels, each in `[0, 1]`.
  @spec from_xyz(t(), {number(), number(), number()}, :xyz | :lab) :: [float()]
  def from_xyz(table, xyz, pcs) do
    run(table, encode(xyz, pcs, table.bits), from_pcs_method(pcs))
  end

  # Converts channels, as a list, to XYZ (D50).
  @spec to_xyz(t(), [number()], :xyz | :lab) :: {float(), float(), float()}
  def to_xyz(table, channels, pcs) do
    table
    |> run(channels, :tetrahedral)
    |> decode(pcs, table.bits)
  end

  # ----- reading --------------------------------------------------------

  defp read_header(
         <<inputs, outputs, grid, _pad, matrix::36-bytes, rest::binary>>,
         bits,
         inputs,
         outputs
       )
       when grid > 0 do
    matrix = for <<value::32-signed <- matrix>>, do: value / 65_536

    table = %__MODULE__{
      bits: bits,
      inputs: inputs,
      outputs: outputs,
      grid: grid,
      matrix: Enum.chunk_every(matrix, 3)
    }

    {:ok, table, rest}
  end

  defp read_header(_rest, _bits, _inputs, _outputs) do
    bad_table_tag()
  end

  defp read_entries(table, <<inputs::16, outputs::16, rest::binary>>)
       when inputs > 1 and outputs > 1 do
    split(table, inputs, outputs, rest)
  end

  defp read_entries(_table, _rest) do
    bad_table_tag()
  end

  defp split(table, input_entries, output_entries, values) do
    width = div(table.bits, 8)
    input_size = table.inputs * input_entries * width
    colors_size = Integer.pow(table.grid, table.inputs) * table.outputs * width
    output_size = table.outputs * output_entries * width

    if input_size + colors_size + output_size <= byte_size(values) do
      {:ok,
       %{
         table
         | input_entries: input_entries,
           output_entries: output_entries,
           input_curves: binary_part(values, 0, input_size),
           colors: binary_part(values, input_size, colors_size),
           output_curves: binary_part(values, input_size + colors_size, output_size)
       }}
    else
      bad_table_tag()
    end
  end

  defp bad_table_tag do
    {:error, %Color.ICC.ParseError{reason: :bad_table_tag}}
  end

  # ----- applying -------------------------------------------------------

  defp from_pcs_method(:lab) do
    :linear
  end

  defp from_pcs_method(:xyz) do
    :tetrahedral
  end

  defp run(table, values, method) do
    values
    |> apply_matrix(table.matrix)
    |> apply_curves(table.input_curves, table.input_entries, table.bits)
    |> Enum.map(&grid_position(&1, table.grid))
    |> interpolate_grid(table, method)
    |> apply_curves(table.output_curves, table.output_entries, table.bits)
  end

  # The matrix is for XYZ, and is the identity for anything else.
  defp apply_matrix([_, _, _] = values, matrix) do
    for row <- matrix do
      row
      |> Enum.zip_with(values, &(&1 * clip(&2)))
      |> Enum.sum()
    end
  end

  defp apply_matrix(values, _matrix) do
    values
  end

  defp apply_curves(values, curves, entries, bits) do
    for {value, channel} <- Enum.with_index(values) do
      {low, share} = grid_position(value, entries)
      first = channel * entries + low
      between(value_at(curves, first, bits), share, fn -> value_at(curves, first + 1, bits) end)
    end
  end

  # The step at or below a value, and the share of the way from it to the
  # next one. That is zero at the last step, which has no next one, so a
  # value that rounding has put a little above 1.0 must not get past it.
  defp grid_position(value, steps) do
    position = clip(value) * (steps - 1)
    low = trunc(position)
    {low, position - low}
  end

  # The ICC does not say how to interpolate, and the results differ where
  # the grid is coarse. This is what littleCMS does: linear in every
  # dimension from Lab, and for the rest between the corners of a
  # tetrahedron in the last three dimensions.
  defp interpolate_grid([_, _, _] = positions, table, :tetrahedral) do
    interpolate_tetrahedron(positions, table, 0)
  end

  defp interpolate_grid([{low, share} | [_, _, _] = rest], table, :tetrahedral) do
    colors = interpolate_tetrahedron(rest, table, low)

    if share == 0.0 do
      colors
    else
      rest
      |> interpolate_tetrahedron(table, low + 1)
      |> Enum.zip_with(colors, &(&2 + (&1 - &2) * share))
    end
  end

  defp interpolate_grid(positions, table, _method) do
    interpolate(positions, table, 0)
  end

  # Goes from the lowest corner of a cell to the highest, along the
  # channel with the largest share first, and adds its share of the
  # change on each edge.
  defp interpolate_tetrahedron([{x, x_share}, {y, y_share}, {z, z_share}], table, index) do
    grid = table.grid
    corner = ((index * grid + x) * grid + y) * grid + z
    edges = Enum.sort([{x_share, grid * grid}, {y_share, grid}, {z_share, 1}], :desc)
    colors = colors_at(table, corner)
    add_edges(edges, table, corner, colors, colors)
  end

  defp add_edges([{share, step} | edges], table, corner, colors, sum) when share > 0.0 do
    corner = corner + step
    next = colors_at(table, corner)
    sum = Enum.zip_with([sum, next, colors], fn [s, n, c] -> s + (n - c) * share end)
    add_edges(edges, table, corner, next, sum)
  end

  defp add_edges(_edges, _table, _corner, _colors, sum) do
    sum
  end

  # Interpolates in one dimension of the grid after another. The first
  # channel is the one whose index varies most slowly.
  defp interpolate([], table, index) do
    colors_at(table, index)
  end

  defp interpolate([{low, share} | rest], table, index) do
    index = index * table.grid + low
    colors = interpolate(rest, table, index)

    if share == 0.0 do
      colors
    else
      Enum.zip_with(colors, interpolate(rest, table, index + 1), &(&1 + (&2 - &1) * share))
    end
  end

  defp colors_at(table, index) do
    for channel <- 0..(table.outputs - 1) do
      value_at(table.colors, index * table.outputs + channel, table.bits)
    end
  end

  defp between(value, share, next) do
    if share == 0.0 do
      value
    else
      value + (next.() - value) * share
    end
  end

  defp value_at(binary, index, bits) do
    skip = index * bits
    <<_::size(^skip), value::size(^bits), _::bits>> = binary
    value / (Bitwise.bsl(1, bits) - 1)
  end

  defp clip(value) do
    min(1.0, max(0.0, value))
  end

  # ----- the profile connection space -----------------------------------

  defp encode({x, y, z}, :xyz, _bits) do
    [x * @xyz_scale, y * @xyz_scale, z * @xyz_scale]
  end

  defp encode(xyz, :lab, bits) do
    {l, a, b} = Lindbloom.xyz_to_lab(xyz, @d50)
    {l_scale, ab_scale} = lab_scales(bits)
    [l / 100 * l_scale, (a + 128) * ab_scale, (b + 128) * ab_scale]
  end

  defp decode([x, y, z], :xyz, _bits) do
    {x / @xyz_scale, y / @xyz_scale, z / @xyz_scale}
  end

  defp decode([l, a, b], :lab, bits) do
    {l_scale, ab_scale} = lab_scales(bits)

    Lindbloom.lab_to_xyz(
      {l / l_scale * 100, a / ab_scale - 128, b / ab_scale - 128},
      @d50
    )
  end

  defp lab_scales(8) do
    {1.0, @ab_scale_8}
  end

  defp lab_scales(16) do
    {@l_scale_16, @ab_scale_16}
  end
end
