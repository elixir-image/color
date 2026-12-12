defmodule Color.Options do
  @moduledoc false

  # Shared checks for the keyword-list options of public functions, so
  # an unknown key or a value that is not a keyword list is an error
  # rather than a crash or a silently ignored option.

  @doc false
  @spec check_keys(term(), [atom()]) :: :ok | {:error, Exception.t()}
  def check_keys(options, valid_keys) when is_list(options) do
    case Enum.reject(options, &known_key?(&1, valid_keys)) do
      [] ->
        :ok

      [{key, _value} | _rest] when is_atom(key) ->
        {:error, %Color.InvalidArgumentError{argument: :option, value: key, valid: valid_keys}}

      [_other | _rest] ->
        {:error, not_a_keyword_list(options)}
    end
  end

  def check_keys(options, _valid_keys) do
    {:error, not_a_keyword_list(options)}
  end

  defp known_key?({key, _value}, valid_keys) do
    key in valid_keys
  end

  defp known_key?(_other, _valid_keys) do
    false
  end

  # The value of a numeric option that must be positive, such as a
  # luminance or a scale that the caller's function divides or
  # multiplies by. It is bounded by `Color.Guards.max_channel/0` and its
  # reciprocal, so that scaling a valid color cannot overflow.
  @doc false
  @spec positive_number(keyword(), atom(), number()) :: {:ok, number()} | {:error, Exception.t()}
  def positive_number(options, key, default) do
    value = Keyword.get(options, key, default)

    max = Color.Guards.max_channel()

    if is_number(value) and value >= 1 / max and value <= max do
      {:ok, value}
    else
      {:error,
       %Color.InvalidArgumentError{
         argument: key,
         value: value,
         valid: "a positive number in [#{1 / max}, #{max}]"
       }}
    end
  end

  # The error for an options argument that is not a keyword list, for
  # the fallback clause of a function whose list clauses come first.
  @doc false
  @spec not_a_keyword_list_error(term()) :: {:error, Exception.t()}
  def not_a_keyword_list_error(options) do
    {:error, not_a_keyword_list(options)}
  end

  defp not_a_keyword_list(options) do
    %Color.InvalidArgumentError{argument: :options, value: options, valid: "a keyword list"}
  end
end
