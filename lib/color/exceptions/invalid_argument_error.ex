defmodule Color.InvalidArgumentError do
  @moduledoc """
  Returned when an argument or option has a value the function cannot
  use: a color space a function cannot work in, an unknown mode, or a
  value of the wrong type or range.

  Has fields:

  * `:argument` — the name of the argument or option, such as `:in`,
    `:hue`, `:t` or `:steps`.

  * `:value` — the value that was given.

  * `:valid` — a description of the values that are accepted, as a
    string or a list.

  """

  defexception [:argument, :value, :valid]

  @impl true
  def exception(bindings) when is_list(bindings) do
    struct!(__MODULE__, bindings)
  end

  @impl true
  def message(%__MODULE__{argument: argument, value: value, valid: valid})
      when is_list(valid) do
    "Invalid #{argument} #{inspect(value)}. Valid values are #{inspect(valid)}"
  end

  def message(%__MODULE__{argument: argument, value: value, valid: valid}) do
    "Invalid #{argument} #{inspect(value)}. Expected #{valid}"
  end
end
