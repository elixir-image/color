defmodule Color.CSS.Numeric do
  @moduledoc false

  # Reads the CSS numeric tokens, a number followed by nothing, a `%` or
  # an angle unit, for both `Color.CSS.Tokenizer` and `Color.CSS.Calc`.
  #
  # A number is an optional sign, digits with an optional fraction (or a
  # fraction alone, as in `.5`) and an optional exponent. CSS has an
  # implementation clamp a number outside the range it supports rather
  # than reject it, so a number too large for a float is `1.0e300` and
  # one too small is zero.

  # Compared with the exponent of a number in scientific notation. Well
  # inside the range of a float, so that scaling a number to its
  # channel's reference range cannot overflow.
  @max_exponent 300

  @largest 1.0e300

  # An exponent with more digits than this is larger than any string is
  # long, so no number of leading or trailing zeros can offset it.
  # Converting it would be slow, and raises for a million digits.
  @max_exponent_digits 15

  @largest_exponent 1_000_000_000_000_000

  # More significant digits than a float holds, 17. The rest are dropped.
  @max_digits 40

  @type unit :: :deg | :rad | :grad | :turn

  @type token :: {:number, float()} | {:percent, float()} | {:hue, float(), unit()}

  @doc false
  # Reads a numeric token at the start of a string and returns it with
  # the rest of the string.
  @spec read(String.t()) :: {:ok, token(), String.t()} | :error
  def read(string) do
    pattern = ~r/^([+-]?)(\d*)(?:\.(\d+))?(?:[eE]([+-]?\d+))?(%|[a-zA-Z]+)?/

    case Regex.run(pattern, string) do
      [match, sign, integer | rest] ->
        read(string, match, sign, integer, rest)

      nil ->
        :error
    end
  end

  defp read(string, match, sign, integer, rest) do
    [fraction, exponent, unit] = Enum.take(rest ++ ["", "", ""], 3)
    remaining = binary_part(string, byte_size(match), byte_size(string) - byte_size(match))

    if integer == "" and fraction == "" do
      :error
    else
      value = to_float(sign, integer, fraction, exponent)
      with_unit(value, String.downcase(unit), remaining)
    end
  end

  defp with_unit(value, "", remaining) do
    {:ok, {:number, value}, remaining}
  end

  defp with_unit(value, "%", remaining) do
    {:ok, {:percent, value}, remaining}
  end

  defp with_unit(value, "deg", remaining) do
    {:ok, {:hue, value, :deg}, remaining}
  end

  defp with_unit(value, "rad", remaining) do
    {:ok, {:hue, value, :rad}, remaining}
  end

  defp with_unit(value, "grad", remaining) do
    {:ok, {:hue, value, :grad}, remaining}
  end

  defp with_unit(value, "turn", remaining) do
    {:ok, {:hue, value, :turn}, remaining}
  end

  defp with_unit(_value, _unknown_unit, _remaining) do
    :error
  end

  @doc false
  # An angle in degrees.
  @spec to_degrees(float(), unit()) :: float()
  def to_degrees(value, :deg) do
    value
  end

  def to_degrees(value, :rad) do
    value * 180 / :math.pi()
  end

  def to_degrees(value, :grad) do
    value * 360 / 400
  end

  def to_degrees(value, :turn) do
    value * 360.0
  end

  # Rewrites the number in scientific notation, with one digit before
  # the point, to test its exponent before converting it.
  defp to_float(sign, integer, fraction, exponent) do
    digits = String.trim_leading(integer <> fraction, "0")
    leading_zeros = byte_size(integer <> fraction) - byte_size(digits)
    scale = byte_size(integer) - leading_zeros - 1 + to_exponent(exponent)

    digits
    |> scientific(scale)
    |> apply_sign(sign)
  end

  defp to_exponent("") do
    0
  end

  defp to_exponent("-" <> digits) do
    -to_exponent(digits)
  end

  defp to_exponent("+" <> digits) do
    to_exponent(digits)
  end

  defp to_exponent(digits) do
    case String.trim_leading(digits, "0") do
      "" ->
        0

      significant when byte_size(significant) <= @max_exponent_digits ->
        String.to_integer(significant)

      _too_many ->
        @largest_exponent
    end
  end

  defp scientific("", _scale) do
    0.0
  end

  defp scientific(_digits, scale) when scale >= @max_exponent do
    @largest
  end

  defp scientific(_digits, scale) when scale <= -@max_exponent do
    0.0
  end

  defp scientific(digits, scale) do
    <<first::binary-size(1), rest::binary>> = String.slice(digits, 0, @max_digits)
    String.to_float("#{first}.#{rest}0e#{scale}")
  end

  defp apply_sign(value, "-") do
    -value
  end

  defp apply_sign(value, _sign) do
    value
  end
end
