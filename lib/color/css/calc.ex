defmodule Color.CSS.Calc do
  @moduledoc """
  A tiny `calc()` expression evaluator for CSS color components.

  Supports:

  * Numeric literals (`255`, `.5`, `-1.2`, `1e2`).

  * Angles (`30deg`, `0.5turn`, `100grad`, `1rad`), evaluated in
    degrees.

  * Percentages (`50%`) — interpreted as the raw percent value
    (`50.0`), *not* as a fraction. Channel parsers in
    `Color.CSS` decide whether to scale.

  * The four arithmetic operators `+ - * /` with the conventional
    precedence and associativity.

  * Parenthesised sub-expressions and nested `calc()`.

  * Identifier references (`r`, `g`, `b`, `h`, `s`, `l`, `alpha`,
    …) that resolve against a `bindings` map. This is what makes
    relative color syntax (`oklch(from teal calc(l + 0.1) c h)`)
    work.

  * The `none` keyword — evaluated as `0.0`.

  * The constants `e`, `pi`, `infinity` and `NaN`, matched without
    regard to case, and `-infinity`.

  Whitespace is ignored.

  Arithmetic follows CSS Values 4: an overflow or a division by zero is
  infinite, and `0 / 0` or `infinity * 0` is NaN. A result that is not
  finite is resolved as CSS does at the top level of `calc()`: NaN is
  `0.0`, and infinity is the largest channel value the library
  accepts, `1.0e15`.

  ## Example

      iex> {:ok, ast} = Color.CSS.Calc.parse("255 / 2")
      iex> {:ok, value} = Color.CSS.Calc.evaluate(ast, %{})
      iex> value
      127.5

      iex> {:ok, ast} = Color.CSS.Calc.parse("l + 0.1")
      iex> {:ok, value} = Color.CSS.Calc.evaluate(ast, %{"l" => 0.5})
      iex> Float.round(value, 4)
      0.6

      iex> {:ok, ast} = Color.CSS.Calc.parse("(r + g + b) / 3")
      iex> {:ok, value} = Color.CSS.Calc.evaluate(ast, %{"r" => 200, "g" => 100, "b" => 50})
      iex> Float.round(value, 4)
      116.6667

      iex> {:ok, ast} = Color.CSS.Calc.parse("1 / 0")
      iex> Color.CSS.Calc.evaluate(ast, %{})
      {:ok, 1.0e15}

      iex> {:ok, ast} = Color.CSS.Calc.parse("NaN + 1")
      iex> Color.CSS.Calc.evaluate(ast, %{})
      {:ok, 0.0}

  """

  alias Color.CSS.Numeric

  # The value an infinite result takes: the largest channel value a
  # conversion accepts.
  @infinity Color.Guards.max_channel()

  # The magnitude above which a result is infinite, for detecting an
  # overflow before it happens: float arithmetic raises rather than
  # returning infinity. It is below the largest float, about 1.8e308,
  # so that rounding in the test itself cannot let an overflow through.
  @max_float 1.0e308

  @typedoc """
  A parsed `calc()` expression: a number, a percentage, an angle in
  degrees, an identifier bound when evaluating, a unary minus or a binary operation.
  """
  @type ast ::
          {:num, float()}
          | {:percent, float()}
          | {:angle, float()}
          | {:ident, String.t()}
          | {:neg, ast()}
          | {:op, :+ | :- | :* | :/, ast(), ast()}

  @doc """
  Parses a calc() body into an AST.

  ### Arguments

  * `string` is the body of a `calc(...)` expression — everything
    between the outermost parens.

  ### Returns

  * `{:ok, ast}` on success, or

  * `{:error, %Color.ParseError{}}` on a parse error.

  ### Example

      iex> Color.CSS.Calc.parse("100% - 10%")
      {:ok, {:op, :-, {:percent, 100.0}, {:percent, 10.0}}}

  """
  @spec parse(String.t()) :: {:ok, ast()} | {:error, Exception.t()}
  def parse(string) when is_binary(string) do
    with {:ok, tokens} <- tokenize(string),
         {:ok, ast, rest} <- parse_expr(tokens) do
      ensure_consumed(ast, rest)
    end
  end

  def parse(other) do
    {:error, %Color.ParseError{input: other, function: "calc", reason: "expected a string"}}
  end

  defp ensure_consumed(ast, []) do
    {:ok, ast}
  end

  defp ensure_consumed(_ast, leftover) do
    {:error, calc_error("unexpected leftover tokens #{inspect(leftover)}")}
  end

  @compile {:inline, calc_error: 1}
  defp calc_error(reason) do
    %Color.ParseError{function: "calc", reason: reason}
  end

  @doc """
  Evaluates a parsed `calc()` AST against a binding map.

  ### Arguments

  * `ast` is a value returned by `parse/1`.

  * `bindings` is a map from identifier strings to numeric values.

  ### Returns

  * `{:ok, float}`, with a result that is not finite resolved as the
    module documentation describes, or

  * `{:error, %Color.ParseError{}}` for an unbound identifier.

  ### Examples

      iex> {:ok, ast} = Color.CSS.Calc.parse("r * 0.5")
      iex> Color.CSS.Calc.evaluate(ast, %{"r" => 200.0})
      {:ok, 100.0}

      iex> {:ok, ast} = Color.CSS.Calc.parse("r * 0.5")
      iex> {:error, %Color.ParseError{}} = Color.CSS.Calc.evaluate(ast, %{})

  """
  @spec evaluate(ast(), %{optional(String.t()) => number()}) ::
          {:ok, float()} | {:error, Exception.t()}
  def evaluate(ast, bindings) when is_map(bindings) do
    with {:ok, value} <- eval(ast, bindings) do
      {:ok, resolve(value)}
    end
  end

  defp resolve(:nan) do
    0.0
  end

  defp resolve(:infinity) do
    @infinity
  end

  defp resolve(:negative_infinity) do
    -@infinity
  end

  # Adding a positive zero turns a negative zero into a positive one.
  defp resolve(value) do
    value
    |> max(-@infinity)
    |> min(@infinity)
    |> Kernel.+(0.0)
  end

  @doc false
  # Whether an expression is a number, a percentage or an angle, or is
  # invalid because it combines an angle with something it cannot be
  # combined with. A percentage added to a number, which CSS rejects,
  # counts as a number.
  @spec type(ast()) :: :number | :percent | :angle | :invalid
  def type({:percent, _value}) do
    :percent
  end

  def type({:angle, _value}) do
    :angle
  end

  def type({:neg, expression}) do
    type(expression)
  end

  def type({:op, operator, lhs, rhs}) do
    operation_type(operator, type(lhs), type(rhs))
  end

  def type(_number_or_identifier) do
    :number
  end

  defp operation_type(operator, type, type)
       when operator in [:+, :-] and type in [:percent, :angle] do
    type
  end

  defp operation_type(operator, type, :number)
       when operator in [:*, :/] and type in [:percent, :angle] do
    type
  end

  defp operation_type(:*, :number, type) when type in [:percent, :angle] do
    type
  end

  defp operation_type(:/, :angle, :angle) do
    :number
  end

  defp operation_type(_operator, lhs, rhs)
       when lhs in [:angle, :invalid] or rhs in [:angle, :invalid] do
    :invalid
  end

  defp operation_type(_operator, _lhs, _rhs) do
    :number
  end

  # ---- AST -----------------------------------------------------------------
  #
  # The AST is a small recursive tagged tuple:
  #
  #   {:num, float}
  #   {:percent, float}
  #   {:angle, float}                    — in degrees
  #   {:ident, name}
  #   {:op, :+ | :- | :* | :/, lhs, rhs}
  #   {:neg, expr}                       — unary minus
  #
  # Parsing is plain recursive descent: expr -> term -> factor -> primary.

  defp parse_expr(tokens) do
    case parse_term(tokens) do
      {:ok, lhs, rest} -> parse_expr_tail(lhs, rest)
      {:error, _} = err -> err
    end
  end

  defp parse_expr_tail(lhs, [{:op, op} | rest]) when op in [:+, :-] do
    case parse_term(rest) do
      {:ok, rhs, rest2} -> parse_expr_tail({:op, op, lhs, rhs}, rest2)
      {:error, _} = err -> err
    end
  end

  defp parse_expr_tail(lhs, rest) do
    {:ok, lhs, rest}
  end

  defp parse_term(tokens) do
    case parse_factor(tokens) do
      {:ok, lhs, rest} -> parse_term_tail(lhs, rest)
      {:error, _} = err -> err
    end
  end

  defp parse_term_tail(lhs, [{:op, op} | rest]) when op in [:*, :/] do
    case parse_factor(rest) do
      {:ok, rhs, rest2} -> parse_term_tail({:op, op, lhs, rhs}, rest2)
      {:error, _} = err -> err
    end
  end

  defp parse_term_tail(lhs, rest) do
    {:ok, lhs, rest}
  end

  # Unary minus / plus.
  defp parse_factor([{:op, :-} | rest]) do
    case parse_factor(rest) do
      {:ok, expr, rest2} -> {:ok, {:neg, expr}, rest2}
      {:error, _} = err -> err
    end
  end

  defp parse_factor([{:op, :+} | rest]) do
    parse_factor(rest)
  end

  defp parse_factor(tokens) do
    parse_primary(tokens)
  end

  defp parse_primary([{:num, n} | rest]) do
    {:ok, {:num, n}, rest}
  end

  defp parse_primary([{:percent, p} | rest]) do
    {:ok, {:percent, p}, rest}
  end

  defp parse_primary([{:angle, degrees} | rest]) do
    {:ok, {:angle, degrees}, rest}
  end

  defp parse_primary([{:ident, name} | rest]) do
    {:ok, {:ident, name}, rest}
  end

  defp parse_primary([:lparen | rest]) do
    case parse_expr(rest) do
      {:ok, expr, [:rparen | rest2]} -> {:ok, expr, rest2}
      {:ok, _, _} -> {:error, calc_error("expected closing `)`")}
      {:error, _} = err -> err
    end
  end

  defp parse_primary([]) do
    {:error, calc_error("unexpected end of expression")}
  end

  defp parse_primary([token | _]) do
    {:error, calc_error("unexpected token #{inspect(token)}")}
  end

  # ---- evaluator -----------------------------------------------------------

  defp eval({:num, n}, _bindings) do
    {:ok, n * 1.0}
  end

  defp eval({:percent, p}, _bindings) do
    {:ok, p * 1.0}
  end

  defp eval({:angle, degrees}, _bindings) do
    {:ok, degrees * 1.0}
  end

  defp eval({:neg, expr}, bindings) do
    with {:ok, value} <- eval(expr, bindings) do
      {:ok, negate(value)}
    end
  end

  defp eval({:ident, "none"}, _bindings) do
    {:ok, 0.0}
  end

  defp eval({:ident, "infinity"}, _bindings) do
    {:ok, :infinity}
  end

  defp eval({:ident, "nan"}, _bindings) do
    {:ok, :nan}
  end

  defp eval({:ident, "e"}, _bindings) do
    {:ok, :math.exp(1)}
  end

  defp eval({:ident, "pi"}, _bindings) do
    {:ok, :math.pi()}
  end

  defp eval({:ident, name}, bindings) do
    case Map.fetch(bindings, name) do
      {:ok, v} -> {:ok, v * 1.0}
      :error -> {:error, calc_error("unknown identifier `#{name}`")}
    end
  end

  defp eval({:op, op, lhs, rhs}, bindings) do
    with {:ok, l} <- eval(lhs, bindings),
         {:ok, r} <- eval(rhs, bindings) do
      apply_op(op, l, r)
    end
  end

  defp apply_op(:+, l, r) do
    {:ok, add(l, r)}
  end

  defp apply_op(:-, l, r) do
    {:ok, add(l, negate(r))}
  end

  defp apply_op(:*, l, r) do
    {:ok, multiply(l, r)}
  end

  defp apply_op(:/, l, r) do
    {:ok, divide(l, r)}
  end

  # ---- IEEE-style arithmetic -----------------------------------------------
  #
  # A value is a float, `:infinity`, `:negative_infinity` or `:nan`.
  # Floats cannot hold the last three, and Erlang raises on an
  # operation whose result would be one, so each is tested for first.

  defp negate(:nan) do
    :nan
  end

  defp negate(:infinity) do
    :negative_infinity
  end

  defp negate(:negative_infinity) do
    :infinity
  end

  defp negate(value) do
    -value
  end

  defp add(:nan, _r) do
    :nan
  end

  defp add(_l, :nan) do
    :nan
  end

  defp add(:infinity, :negative_infinity) do
    :nan
  end

  defp add(:negative_infinity, :infinity) do
    :nan
  end

  defp add(l, _r) when is_atom(l) do
    l
  end

  defp add(_l, r) when is_atom(r) do
    r
  end

  defp add(l, r) when l > 0 and r > 0 and l > @max_float - r do
    :infinity
  end

  defp add(l, r) when l < 0 and r < 0 and l < -@max_float - r do
    :negative_infinity
  end

  defp add(l, r) do
    l + r
  end

  defp multiply(:nan, _r) do
    :nan
  end

  defp multiply(_l, :nan) do
    :nan
  end

  defp multiply(l, r) when is_atom(l) and r == 0 do
    :nan
  end

  defp multiply(l, r) when is_atom(r) and l == 0 do
    :nan
  end

  defp multiply(l, r) when is_atom(l) or is_atom(r) do
    signed_infinity(sign(l) * sign(r))
  end

  defp multiply(l, r) when abs(r) > 1 and abs(l) > @max_float / abs(r) do
    signed_infinity(sign(l) * sign(r))
  end

  defp multiply(l, r) do
    l * r
  end

  defp divide(:nan, _r) do
    :nan
  end

  defp divide(_l, :nan) do
    :nan
  end

  defp divide(l, r) when is_atom(l) and is_atom(r) do
    :nan
  end

  defp divide(l, r) when is_atom(r) do
    0.0 * sign(l) * sign(r)
  end

  defp divide(l, r) when r == 0 and l == 0 do
    :nan
  end

  defp divide(l, r) when r == 0 or is_atom(l) do
    signed_infinity(sign(l) * sign(r))
  end

  defp divide(l, r) when abs(r) < 1 and abs(l) > @max_float * abs(r) do
    signed_infinity(sign(l) * sign(r))
  end

  defp divide(l, r) do
    l / r
  end

  defp sign(:infinity) do
    1
  end

  defp sign(:negative_infinity) do
    -1
  end

  # The sign bit rather than a comparison, so that a negative zero is
  # negative: `1 / (-5 * 0)` is negative infinity.
  defp sign(value) do
    case <<value::float>> do
      <<1::1, _rest::63>> -> -1
      _positive -> 1
    end
  end

  defp signed_infinity(sign) when sign < 0 do
    :negative_infinity
  end

  defp signed_infinity(_sign) do
    :infinity
  end

  # ---- tokenizer -----------------------------------------------------------
  #
  # Tokens:
  #   {:num, float}
  #   {:percent, float}
  #   {:angle, float}
  #   {:ident, name}
  #   {:op, :+ | :- | :* | :/}
  #   :lparen | :rparen

  defp tokenize(string) do
    tok(string, [])
  end

  defp tok("", acc) do
    {:ok, Enum.reverse(acc)}
  end

  defp tok(<<c, rest::binary>>, acc) when c in [?\s, ?\t, ?\n, ?\r, ?\f] do
    tok(rest, acc)
  end

  defp tok("(" <> rest, acc) do
    tok(rest, [:lparen | acc])
  end

  defp tok(")" <> rest, acc) do
    tok(rest, [:rparen | acc])
  end

  defp tok("+" <> rest, acc) do
    tok(rest, [{:op, :+} | acc])
  end

  defp tok("-" <> rest, acc) do
    tok(rest, [{:op, :-} | acc])
  end

  defp tok("*" <> rest, acc) do
    tok(rest, [{:op, :*} | acc])
  end

  defp tok("/" <> rest, acc) do
    tok(rest, [{:op, :/} | acc])
  end

  defp tok(<<c, _rest::binary>> = string, acc) when c in ?0..?9 or c == ?. do
    case Numeric.read(string) do
      {:ok, {:number, n}, rest} -> tok(rest, [{:num, n} | acc])
      {:ok, {:percent, p}, rest} -> tok(rest, [{:percent, p} | acc])
      {:ok, {:hue, n, unit}, rest} -> tok(rest, [{:angle, Numeric.to_degrees(n, unit)} | acc])
      :error -> {:error, calc_error("bad number")}
    end
  end

  defp tok(<<c, _rest::binary>> = string, acc) when c in ?a..?z or c in ?A..?Z or c == ?_ do
    [ident] = Regex.run(~r/^[a-zA-Z0-9_-]+/, string)
    rest = binary_part(string, byte_size(ident), byte_size(string) - byte_size(ident))

    identifier(String.downcase(ident), rest, acc)
  end

  defp tok(string, _acc) do
    {:error, calc_error("unexpected char #{inspect(String.first(string))}")}
  end

  # A `calc()` inside another is a parenthesised expression.
  defp identifier("calc", "(" <> rest, acc) do
    tok(rest, [:lparen | acc])
  end

  defp identifier(ident, rest, acc) do
    tok(rest, [{:ident, ident} | acc])
  end
end
