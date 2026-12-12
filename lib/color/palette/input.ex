defmodule Color.Palette.Input do
  @moduledoc false

  # Checks for the caller input the palette functions take. The
  # palette API raises `Color.PaletteError` for bad input until color
  # 2.0 moves it to tagged tuples, so a bad seed color, gamut or token
  # space raises that, never a `MatchError` from a conversion inside.

  # The structs `Color.DesignTokens.encode_token/2` can write that a
  # `:space` option can name. `Color.RGB` is not one, because a
  # conversion to it needs a working space the option cannot carry.
  @token_spaces [
    Color.SRGB,
    Color.HSL,
    Color.HSV,
    Color.Lab,
    Color.LCHab,
    Color.Oklab,
    Color.Oklch,
    Color.AdobeRGB,
    Color.Rec2020,
    Color.XYZ
  ]

  @probe %Color.SRGB{r: 0.5, g: 0.5, b: 0.5}

  # Keeps the input's own color space, as `Color.new/1` does.
  @doc false
  @spec new!(term(), atom(), String.t()) :: Color.t()
  def new!(input, reason, label) do
    case Color.new(input) do
      {:ok, %_struct{} = color} -> color
      {:error, exception} -> raise_invalid(input, exception, reason, label)
    end
  end

  @doc false
  @spec srgb!(term(), atom(), String.t()) :: Color.SRGB.t()
  def srgb!(input, reason, label) do
    convert!(input, Color.SRGB, reason, label)
  end

  @doc false
  @spec oklch!(term(), atom(), String.t()) :: Color.Oklch.t()
  def oklch!(input, reason, label) do
    convert!(input, Color.Oklch, reason, label)
  end

  @doc false
  @spec oklab!(term(), atom(), String.t()) :: Color.Oklab.t()
  def oklab!(input, reason, label) do
    convert!(input, Color.Oklab, reason, label)
  end

  defp convert!(input, target, reason, label) do
    case Color.convert(input, target) do
      {:ok, color} ->
        color

      {:error, exception} ->
        raise_invalid(input, exception, reason, label)
    end
  end

  @spec raise_invalid(term(), Exception.t(), atom(), String.t()) :: no_return()
  defp raise_invalid(input, exception, reason, label) do
    raise Color.PaletteError,
      reason: reason,
      detail: "#{label} #{inspect(input)} is not a valid color: #{Exception.message(exception)}"
  end

  # A list of colors must be a proper list: an improper tail would
  # otherwise raise from inside `Enum`.
  @doc false
  @spec colors!(term()) :: list()
  def colors!(colors) when is_list(colors) do
    if List.improper?(colors) do
      raise Color.PaletteError,
        reason: :invalid_colors,
        detail: "#{inspect(colors)} is not a proper list of colors"
    else
      colors
    end
  end

  def colors!(colors) do
    raise Color.PaletteError,
      reason: :invalid_colors,
      detail: "#{inspect(colors)} is not a list of colors"
  end

  @doc false
  @spec options!(term()) :: keyword()
  def options!(options) do
    if Keyword.keyword?(options) do
      options
    else
      raise Color.PaletteError,
        reason: :invalid_options,
        detail: "options must be a keyword list, got #{inspect(options)}"
    end
  end

  @doc false
  @spec boolean!(term(), atom()) :: boolean()
  def boolean!(value, _key) when is_boolean(value) do
    value
  end

  def boolean!(value, key) do
    raise Color.PaletteError,
      reason: :invalid_option,
      detail: "#{inspect(key)} must be true or false, got #{inspect(value)}"
  end

  @doc false
  @spec gamut!(term()) :: atom()
  def gamut!(gamut) do
    case Color.RGB.WorkingSpace.rgb_conversion_matrix(gamut) do
      {:ok, _matrix} ->
        gamut

      {:error, _exception} ->
        raise Color.PaletteError,
          reason: :invalid_gamut,
          detail: "#{inspect(gamut)} is not an RGB working space"
    end
  end

  @doc false
  @spec token_space!(term()) :: term()
  def token_space!(space) do
    case Color.convert(@probe, space) do
      {:ok, %module{}} when module in @token_spaces ->
        space

      _other ->
        raise Color.PaletteError,
          reason: :invalid_space,
          detail:
            "#{inspect(space)} is not a color space design tokens can be written in " <>
              "(one of #{inspect(@token_spaces)})"
    end
  end
end
