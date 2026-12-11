defmodule Color.Harmony do
  @moduledoc """
  Color harmony helpers — rotations and named combinations on the hue
  circle.

  All helpers operate in **Oklch** by default, which gives visually
  consistent rotations across the hue wheel. Pass `:in` to select a
  different cylindrical space (`Color.LCHab`, `Color.LCHuv`,
  `Color.HSLuv`, `Color.HPLuv`, `Color.HSL`, `Color.HSV`).

  Every function accepts any color accepted by `Color.new/1`.
  `rotate_hue/3` returns `{:ok, color}` with one `Color.SRGB` struct;
  the named combinations return `{:ok, colors}`, a list of
  `Color.SRGB` structs starting with the input color. An `:in` space
  that has no hue, a rotation or spread that is not a number, or an
  unknown option returns `{:error, %Color.InvalidArgumentError{}}`.

  """

  @hue_spaces [
    Color.Oklch,
    Color.LCHab,
    Color.LCHuv,
    Color.HSLuv,
    Color.HPLuv,
    Color.HSL,
    Color.HSV
  ]

  @doc """
  Rotates a color's hue by `degrees`.

  ### Arguments

  * `color` is any color accepted by `Color.new/1`.

  * `degrees` is the rotation in degrees. Positive is
    counter-clockwise on the hue wheel.

  * `options` is a keyword list.

  ### Options

  * `:in` is the cylindrical color space to rotate in: `Color.Oklch`
    (default), `Color.LCHab`, `Color.LCHuv`, `Color.HSLuv`,
    `Color.HPLuv`, `Color.HSL` or `Color.HSV`.

  ### Returns

  * `{:ok, %Color.SRGB{}}`, or

  * `{:error, %Color.InvalidArgumentError{}}` when `degrees` is not a
    number, `:in` is not a cylindrical space, or `options` is not a
    keyword list or has an unknown key, or

  * `{:error, exception}` when the color cannot be converted.

  ### Example

      iex> {:ok, rotated} = Color.Harmony.rotate_hue("red", 120)
      iex> hex = Color.SRGB.to_hex(rotated)
      iex> String.starts_with?(hex, "#")
      true

  """
  @spec rotate_hue(Color.input(), number(), keyword()) ::
          {:ok, Color.SRGB.t()} | {:error, Exception.t()}
  def rotate_hue(color, degrees, options \\ []) do
    with {:ok, space} <- hue_space(options),
         :ok <- check_number(:degrees, degrees),
         {:ok, cyl} <- Color.convert(color, space) do
      rotated = do_rotate(space, cyl, degrees)
      Color.convert(rotated, Color.SRGB)
    end
  end

  @doc """
  Returns the two-color complementary pair (`[input, +180°]`).

  ### Arguments

  * `color` is any color accepted by `Color.new/1`.

  * `options` is a keyword list.

  ### Options

  * `:in` is the cylindrical color space to rotate in, as for
    `rotate_hue/3`. Defaults to `Color.Oklch`.

  ### Returns

  * `{:ok, [%Color.SRGB{}, %Color.SRGB{}]}`, or

  * `{:error, exception}` as for `rotate_hue/3`.

  ### Example

      iex> {:ok, colors} = Color.Harmony.complementary("red")
      iex> Enum.map(colors, &Color.to_hex/1)
      [{:ok, "#ff0000"}, {:ok, "#00a9db"}]

  """
  @spec complementary(Color.input(), keyword()) ::
          {:ok, [Color.SRGB.t()]} | {:error, Exception.t()}
  def complementary(color, options \\ []) do
    harmonic_set(color, [0, 180], options)
  end

  @doc """
  Returns the three-color analogous set (`[-30°, 0, +30°]`).

  ### Arguments

  * `color` is any color accepted by `Color.new/1`.

  * `options` is a keyword list.

  ### Options

  * `:in` is the cylindrical color space to rotate in, as for
    `rotate_hue/3`. Defaults to `Color.Oklch`.

  * `:spread` is the angle in degrees between each neighbour and the
    base hue. Defaults to `30`.

  ### Returns

  * `{:ok, [%Color.SRGB{}, %Color.SRGB{}, %Color.SRGB{}]}` ordered
    `[anchor, anchor - spread, anchor + spread]`, or

  * `{:error, %Color.InvalidArgumentError{}}` when `:spread` is not a
    number, or

  * `{:error, exception}` as for `rotate_hue/3`.

  ### Example

      iex> {:ok, colors} = Color.Harmony.analogous("red")
      iex> Enum.map(colors, &Color.to_hex/1)
      [{:ok, "#ff0000"}, {:ok, "#f50084"}, {:ok, "#ef4600"}]

  """
  @spec analogous(Color.input(), keyword()) ::
          {:ok, [Color.SRGB.t()]} | {:error, Exception.t()}
  def analogous(color, options \\ []) do
    with {:ok, spread, options} <- spread_option(options) do
      harmonic_set(color, [0, -spread, spread], options)
    end
  end

  @doc """
  Returns the three-color triadic set (`[0, +120°, +240°]`).

  ### Arguments

  * `color` is any color accepted by `Color.new/1`.

  * `options` is a keyword list.

  ### Options

  * `:in` is the cylindrical color space to rotate in, as for
    `rotate_hue/3`. Defaults to `Color.Oklch`.

  ### Returns

  * `{:ok, [%Color.SRGB{}, %Color.SRGB{}, %Color.SRGB{}]}`, or

  * `{:error, exception}` as for `rotate_hue/3`.

  ### Example

      iex> {:ok, colors} = Color.Harmony.triadic("red")
      iex> Enum.map(colors, &Color.to_hex/1)
      [{:ok, "#ff0000"}, {:ok, "#00ae00"}, {:ok, "#4f70ff"}]

  """
  @spec triadic(Color.input(), keyword()) ::
          {:ok, [Color.SRGB.t()]} | {:error, Exception.t()}
  def triadic(color, options \\ []) do
    harmonic_set(color, [0, 120, 240], options)
  end

  @doc """
  Returns the four-color tetradic set (`[0, +90°, +180°, +270°]`).

  ### Arguments

  * `color` is any color accepted by `Color.new/1`.

  * `options` is a keyword list.

  ### Options

  * `:in` is the cylindrical color space to rotate in, as for
    `rotate_hue/3`. Defaults to `Color.Oklch`.

  ### Returns

  * `{:ok, [%Color.SRGB{}, %Color.SRGB{}, %Color.SRGB{}, %Color.SRGB{}]}`, or

  * `{:error, exception}` as for `rotate_hue/3`.

  ### Example

      iex> {:ok, colors} = Color.Harmony.tetradic("red")
      iex> Enum.map(colors, &Color.to_hex/1)
      [{:ok, "#ff0000"}, {:ok, "#7b9900"}, {:ok, "#00a9db"}, {:ok, "#a34fff"}]

  """
  @spec tetradic(Color.input(), keyword()) ::
          {:ok, [Color.SRGB.t()]} | {:error, Exception.t()}
  def tetradic(color, options \\ []) do
    harmonic_set(color, [0, 90, 180, 270], options)
  end

  @doc """
  Returns the three-color split-complementary set
  (`[0, 180 − spread, 180 + spread]`).

  ### Arguments

  * `color` is any color accepted by `Color.new/1`.

  * `options` is a keyword list.

  ### Options

  * `:in` is the cylindrical color space to rotate in, as for
    `rotate_hue/3`. Defaults to `Color.Oklch`.

  * `:spread` is the angle in degrees between each neighbour and the
    base hue. Defaults to `30`.

  ### Returns

  * `{:ok, [%Color.SRGB{}, %Color.SRGB{}, %Color.SRGB{}]}`, or

  * `{:error, %Color.InvalidArgumentError{}}` when `:spread` is not a
    number, or

  * `{:error, exception}` as for `rotate_hue/3`.

  ### Example

      iex> {:ok, colors} = Color.Harmony.split_complementary("red")
      iex> Enum.map(colors, &Color.to_hex/1)
      [{:ok, "#ff0000"}, {:ok, "#00b48c"}, {:ok, "#0090ff"}]

  """
  @spec split_complementary(Color.input(), keyword()) ::
          {:ok, [Color.SRGB.t()]} | {:error, Exception.t()}
  def split_complementary(color, options \\ []) do
    with {:ok, spread, options} <- spread_option(options) do
      harmonic_set(color, [0, 180 - spread, 180 + spread], options)
    end
  end

  defp harmonic_set(color, degrees_list, options) do
    with {:ok, space} <- hue_space(options),
         {:ok, cyl} <- Color.convert(color, space) do
      colors =
        Enum.map(degrees_list, fn deg ->
          rotated = do_rotate(space, cyl, deg)
          {:ok, srgb} = Color.convert(rotated, Color.SRGB)
          srgb
        end)

      {:ok, colors}
    end
  end

  defp do_rotate(Color.Oklch, c, deg) do
    %{c | h: wrap(c.h + deg)}
  end

  defp do_rotate(Color.LCHab, c, deg) do
    %{c | h: wrap(c.h + deg)}
  end

  defp do_rotate(Color.LCHuv, c, deg) do
    %{c | h: wrap(c.h + deg)}
  end

  defp do_rotate(Color.HSLuv, c, deg) do
    %{c | h: wrap(c.h + deg)}
  end

  defp do_rotate(Color.HPLuv, c, deg) do
    %{c | h: wrap(c.h + deg)}
  end

  defp do_rotate(Color.HSL, c, deg) do
    %{c | h: wrap(c.h * 360 + deg) / 360}
  end

  defp do_rotate(Color.HSV, c, deg) do
    %{c | h: wrap(c.h * 360 + deg) / 360}
  end

  defp hue_space(options) do
    with :ok <- Color.Options.check_keys(options, [:in]) do
      space = Keyword.get(options, :in, Color.Oklch)

      if space in @hue_spaces do
        {:ok, space}
      else
        {:error, %Color.InvalidArgumentError{argument: :in, value: space, valid: @hue_spaces}}
      end
    end
  end

  # Takes `:spread` out of the options of `analogous/2` and
  # `split_complementary/2`, leaving the options `hue_space/1` checks.
  defp spread_option(options) do
    with :ok <- Color.Options.check_keys(options, [:in, :spread]),
         {spread, options} = Keyword.pop(options, :spread, 30),
         :ok <- check_number(:spread, spread) do
      {:ok, spread, options}
    end
  end

  defp check_number(_argument, value) when is_number(value) do
    :ok
  end

  defp check_number(argument, value) do
    {:error, %Color.InvalidArgumentError{argument: argument, value: value, valid: "a number"}}
  end

  defp wrap(h) do
    r = :math.fmod(h, 360)

    if r < 0 do
      r + 360
    else
      r
    end
  end
end
