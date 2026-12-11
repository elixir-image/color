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
