defmodule Color.Interpolation do
  @moduledoc false

  # Interpolation between two colors already in the same space, shared
  # by `Color.Mix` and CSS `color-mix()`. It follows CSS Color 4,
  # section 12:
  #
  # * Every component but the hue is interpolated premultiplied by
  #   alpha, and the result is divided by the interpolated alpha.
  #
  # * The hue of an achromatic color (zero chroma or saturation) is
  #   powerless, and is treated as missing: it takes the other color's
  #   hue, so mixing gray with blue does not pass through red.
  #
  # * The hue follows the `:shorter`, `:longer`, `:increasing` or
  #   `:decreasing` arc.
  #
  # The `kind` names the layout of the two colors: a color module, or
  # `:hwb` for the `%{h: degrees, w: unit, b: unit, alpha: alpha}` map
  # CSS `color-mix(in hwb, …)` uses.

  # A chroma at or below these is achromatic. The LCH value is the one
  # in the CSS Color 4 sample conversion code. CSS uses 0.000004 for
  # Oklch with its recomputed Oklab matrices; `Color.Oklab` uses the
  # original ten-digit matrices, which leave white and grays with an
  # Oklch chroma of up to 0.0001, so the threshold sits above that and
  # far below a visible tint (`#fefeff` has a chroma of 0.0014). The
  # others absorb the floating-point error of a conversion.
  @lch_epsilon 0.0015
  @oklch_epsilon 0.0002
  @unit_epsilon 1.0e-9
  @percent_epsilon 1.0e-6

  @rectangular %{
    Color.SRGB => [:r, :g, :b],
    Color.RGB => [:r, :g, :b],
    Color.AdobeRGB => [:r, :g, :b],
    Color.Rec2020 => [:r, :g, :b],
    Color.XYZ => [:x, :y, :z],
    Color.Lab => [:l, :a, :b],
    Color.Oklab => [:l, :a, :b],
    Color.Luv => [:l, :u, :v],
    Color.IPT => [:i, :p, :t],
    Color.JzAzBz => [:jz, :az, :bz]
  }

  # `{components, hue scale}`: the hue is in degrees when the scale is
  # 1, and in turns when it is 360.
  @polar %{
    Color.Oklch => {[:l, :c], 1},
    Color.LCHab => {[:l, :c], 1},
    Color.LCHuv => {[:l, :c], 1},
    Color.HSLuv => {[:s, :l], 1},
    Color.HPLuv => {[:s, :l], 1},
    Color.HSL => {[:s, :l], 360},
    Color.HSV => {[:s, :v], 360},
    :hwb => {[:w, :b], 1}
  }

  @doc false
  @spec interpolate(module() | :hwb, map(), map(), number(), atom()) :: map()
  def interpolate(kind, a, b, t, _hue_mode) when is_map_key(@rectangular, kind) do
    a
    |> lerp_components(b, t, Map.fetch!(@rectangular, kind))
    |> Map.put(:alpha, lerp_alpha(a.alpha, b.alpha, t))
  end

  def interpolate(kind, a, b, t, hue_mode) when is_map_key(@polar, kind) do
    {components, scale} = Map.fetch!(@polar, kind)
    {hue_a, hue_b} = hues(kind, a, b, scale)
    hue = hue_lerp(hue_a, hue_b, t, hue_mode) / scale

    a
    |> lerp_components(b, t, components)
    |> Map.put(:h, hue)
    |> Map.put(:alpha, lerp_alpha(a.alpha, b.alpha, t))
  end

  # Premultiplies each component by its color's alpha, interpolates,
  # and divides by the interpolated alpha. A fully transparent result
  # has no color to recover, so its components are interpolated as
  # they are.
  defp lerp_components(a, b, t, components) do
    alpha_a = opacity(a.alpha)
    alpha_b = opacity(b.alpha)
    alpha = lerp(alpha_a, alpha_b, t)

    Enum.reduce(components, a, fn component, acc ->
      Map.put(acc, component, lerp_component(a, b, component, alpha_a, alpha_b, alpha, t))
    end)
  end

  defp lerp_component(a, b, component, _alpha_a, _alpha_b, alpha, t) when alpha == 0 do
    lerp(Map.fetch!(a, component), Map.fetch!(b, component), t)
  end

  defp lerp_component(a, b, component, alpha_a, alpha_b, alpha, t) do
    premultiplied_a = Map.fetch!(a, component) * alpha_a
    premultiplied_b = Map.fetch!(b, component) * alpha_b
    lerp(premultiplied_a, premultiplied_b, t) / alpha
  end

  # Returns the two hues in degrees, a powerless hue replaced by the
  # other color's.
  defp hues(kind, a, b, scale) do
    hue_a = a.h * scale
    hue_b = b.h * scale

    case {achromatic?(kind, a), achromatic?(kind, b)} do
      {true, false} -> {hue_b, hue_b}
      {false, true} -> {hue_a, hue_a}
      _other -> {hue_a, hue_b}
    end
  end

  defp achromatic?(Color.Oklch, color) do
    color.c <= @oklch_epsilon
  end

  defp achromatic?(kind, color) when kind in [Color.LCHab, Color.LCHuv] do
    color.c <= @lch_epsilon
  end

  defp achromatic?(kind, color) when kind in [Color.HSLuv, Color.HPLuv] do
    color.s <= @percent_epsilon
  end

  defp achromatic?(Color.HSL, color) do
    color.s <= @unit_epsilon
  end

  # HSV is HWB with whiteness (1 - s)v and blackness 1 - v, whose sum
  # reaches 1 when s or v is zero.
  defp achromatic?(Color.HSV, color) do
    color.s * color.v <= @unit_epsilon
  end

  defp achromatic?(:hwb, color) do
    color.w + color.b >= 1 - @unit_epsilon
  end

  defp opacity(nil) do
    1.0
  end

  defp opacity(alpha) do
    alpha
  end

  defp lerp(a, b, t) do
    a + (b - a) * t
  end

  defp lerp_alpha(nil, nil, _t) do
    nil
  end

  defp lerp_alpha(a, b, t) do
    lerp(opacity(a), opacity(b), t)
  end

  # Hue interpolation following CSS Color 4. Hues are in degrees; the
  # result is on `[0, 360)`.
  defp hue_lerp(h1, h2, t, mode) do
    h1 = wrap_360(h1)
    h2 = wrap_360(h2)
    {h1, h2} = fixup_hues(h1, h2, mode)
    wrap_360(lerp(h1, h2, t))
  end

  # Unwraps one of the two hues so that a straight interpolation between
  # them takes the arc the hue mode asks for.
  defp fixup_hues(h1, h2, :shorter) do
    cond do
      h2 - h1 > 180 -> {h1 + 360, h2}
      h2 - h1 < -180 -> {h1, h2 + 360}
      true -> {h1, h2}
    end
  end

  defp fixup_hues(h1, h2, :longer) do
    diff = h2 - h1

    cond do
      0 < diff and diff < 180 -> {h1 + 360, h2}
      -180 < diff and diff <= 0 -> {h1, h2 + 360}
      true -> {h1, h2}
    end
  end

  defp fixup_hues(h1, h2, :increasing) when h2 < h1 do
    {h1, h2 + 360}
  end

  defp fixup_hues(h1, h2, :decreasing) when h1 < h2 do
    {h1 + 360, h2}
  end

  defp fixup_hues(h1, h2, _mode) do
    {h1, h2}
  end

  defp wrap_360(h) do
    r = :math.fmod(h, 360)

    if r < 0 do
      r + 360
    else
      r
    end
  end
end
