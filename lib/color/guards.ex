defmodule Color.Guards do
  @moduledoc false

  # Guards imported by the color-space modules. This module must not
  # refer to any color struct: each space module imports it at compile
  # time, so a struct reference here would make the two wait on each
  # other, and compilers before Elixir 1.20 report that as a deadlock.

  # The largest magnitude a channel may have. No color has a channel
  # anywhere near it, and every conversion stays inside the float range
  # for channels within it: without a bound, an sRGB channel of 1e129,
  # a Lab channel of 1e105 or an Oklab channel of 1e51 overflows.
  @max_channel 1.0e15

  defguard is_channel(value)
           when is_number(value) and value >= -@max_channel and value <= @max_channel

  # The bound `is_channel/1` applies, for error messages.
  @doc false
  @spec max_channel() :: float()
  def max_channel do
    @max_channel
  end

  # A valid `:alpha`: `nil`, or a number in `[0, 1]`. Used in the
  # guards of each space's `to_xyz`, where it costs nothing, so a
  # conversion that `Color.convert/2` has already checked is not
  # checked again.
  defguard is_alpha(value)
           when is_nil(value) or (is_number(value) and value >= 0 and value <= 1)

  # An XYZ struct whose channels and alpha are valid, for the guards of
  # each space's `from_xyz`. It tests the fields only, so it is used
  # with a `%Color.XYZ{}` pattern.
  defguard is_valid_xyz(xyz)
           when is_channel(xyz.x) and is_channel(xyz.y) and is_channel(xyz.z) and
                  is_alpha(xyz.alpha)

  # A white LED colour temperature in Kelvin inside the range
  # `Color.Temperature.xy/1` is valid over. Outside it the Planckian
  # polynomial gives meaningless chromaticities, and at the extremes
  # it overflows.
  defguard is_kelvin(value) when is_number(value) and value >= 1667 and value <= 25_000
end
