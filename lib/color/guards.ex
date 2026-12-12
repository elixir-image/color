defmodule Color.Guards do
  @moduledoc false

  # Guards imported by the color-space modules. This module must not
  # refer to any color struct: each space module imports it at compile
  # time, so a struct reference here would make the two wait on each
  # other, and compilers before Elixir 1.20 report that as a deadlock.

  # A valid `:alpha`: `nil`, or a number in `[0, 1]`. Used in the
  # guards of each space's `to_xyz`, where it costs nothing, so a
  # conversion that `Color.convert/2` has already checked is not
  # checked again.
  defguard is_alpha(value)
           when is_nil(value) or (is_number(value) and value >= 0 and value <= 1)
end
