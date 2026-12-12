# `Color.Palette.Visualizer` is a `Plug.Router`. It is only
# defined when both `:plug` and `:plug_router` are available
# (i.e., when the consumer has added `{:plug, "~> 1.15"}` to
# their deps). When `:plug` isn't installed, the module simply
# doesn't exist — calling any function on it raises the
# standard `UndefinedFunctionError: module not available`,
# which is the conventional Elixir signal for "you're missing
# a dependency."
if Code.ensure_loaded?(Plug.Router) do
  defmodule Color.Palette.Visualizer do
    @moduledoc """
    A web-based visualizer for the palettes produced by
    `Color.Palette`.

    This module is a `Plug.Router` that can be mounted inside a
    Phoenix or Plug application, or run standalone during
    development via `Color.Palette.Visualizer.Standalone`.

    ## Views

    * `/tonal` — [UI Colors](https://uicolors.app/) style. One seed
      becomes a row of swatches with hex, OKLCH, and contrast
      values, plus exportable CSS custom properties and Tailwind
      config.

    * `/theme` — [Material Theme Builder](https://material-foundation.github.io/material-theme-builder/)
      style. Five tonal scales and a grid of Material Design 3
      role tokens (primary / on-primary / surface / outline / …)
      for light and dark schemes.

    * `/contrast` — [Adobe Leonardo](https://leonardocolor.io/)
      style. Contrast-targeted swatches against a chosen background
      and a pass/fail matrix for common text sizes.

    * `/scale` — Matt Ström-Awn's contrast-constrained tonal scale.

    * `/gamut` — CIE chromaticity diagram with overlayable RGB
      working spaces and the optional planckian locus.

    * `/sort` — perceptually-ordered swatch strip from a free-form
      list of colours (rainbow, stepped-hue grid, lightness ramp,
      or material-aware PBR order).

    * `/spectrum` — diagnostic view: a hue-frequency strip of the
      input colour list, with achromatic entries shown separately
      by lightness. Useful for spotting hue gaps and
      achromatic/chromatic balance in any palette.

    All state lives in the URL — copy a URL and you've shared the
    palette.

    ## Mounting in Phoenix

    In your `router.ex`:

        forward "/palette", Color.Palette.Visualizer

    ## Running standalone

        Color.Palette.Visualizer.Standalone.start(port: 4001)

    ## Optional dependencies

    The visualizer pulls in `:plug` (required for the router) and
    `:bandit` (only used by the standalone helper). Both are
    declared `optional: true` in this library's `mix.exs`, so you
    must add them to your own project's deps to use the visualizer:

        {:plug, "~> 1.15"},
        {:bandit, "~> 1.5"}

    The core palette algorithms have no such dependency and will
    compile without either of these in place. This module itself
    is only compiled when `:plug` is present — without it,
    `Color.Palette.Visualizer` doesn't exist as a module.

    """

    use Plug.Router

    import Color.Guards, only: [is_channel: 1]

    # The longest numeric parameter that is converted to a number. Any
    # other takes its default, as one that is not a number does.
    @max_number_bytes 32

    plug(Plug.Logger, log: :debug)
    plug(:match)
    plug(Plug.Parsers, parsers: [:urlencoded], pass: ["text/*"])
    plug(:dispatch)

    @doc """
    Prepares the visualizer's plug options.

    ### Arguments

    * `options` is the options given where the plug is mounted. The
      visualizer takes none, so they pass through unchanged.

    ### Returns

    * The options, unchanged.

    ### Example

        iex> Color.Palette.Visualizer.init([])
        []

    """
    @impl Plug
    @spec init(Plug.opts()) :: Plug.opts()
    def init(options) do
      super(options)
    end

    @doc """
    Serves a visualizer request: routes it to the tonal, theme,
    contrast-scale, gamut or asset view and renders the response.

    ### Arguments

    * `conn` is the `Plug.Conn` for the request.

    * `options` is the value `init/1` returned.

    ### Returns

    * The `Plug.Conn` with its response set. An unknown path gets a
      404 response.

    ### Example

        iex> conn = Plug.Test.conn(:get, "/")
        iex> Color.Palette.Visualizer.call(conn, []).status
        302

    """
    @impl Plug
    @spec call(Plug.Conn.t(), Plug.opts()) :: Plug.Conn.t()
    def call(conn, options) do
      super(conn, options)
    end

    alias Color.Palette.Visualizer.Assets
    alias Color.Palette.Visualizer.ContrastScaleView
    alias Color.Palette.Visualizer.ContrastView
    alias Color.Palette.Visualizer.GamutView
    alias Color.Palette.Visualizer.SortView
    alias Color.Palette.Visualizer.SpectrumView
    alias Color.Palette.Visualizer.ThemeView
    alias Color.Palette.Visualizer.TonalView

    get "/" do
      base = base_path(conn)

      conn
      |> Plug.Conn.put_resp_header("location", base <> "/tonal")
      |> Plug.Conn.send_resp(302, "")
    end

    get "/tonal" do
      params = parse_params(conn.params, :tonal)
      html(conn, TonalView.render(params, base_path(conn)))
    end

    get "/theme" do
      params = parse_params(conn.params, :theme)
      html(conn, ThemeView.render(params, base_path(conn)))
    end

    get "/contrast" do
      params = parse_params(conn.params, :contrast)
      html(conn, ContrastView.render(params, base_path(conn)))
    end

    get "/scale" do
      params = parse_params(conn.params, :scale)
      html(conn, ContrastScaleView.render(params, base_path(conn)))
    end

    get "/gamut" do
      params = parse_params(conn.params, :gamut)
      html(conn, GamutView.render(params, base_path(conn)))
    end

    get "/sort" do
      params = parse_params(conn.params, :sort)
      html(conn, SortView.render(params, base_path(conn)))
    end

    get "/spectrum" do
      params = parse_params(conn.params, :spectrum)
      html(conn, SpectrumView.render(params, base_path(conn)))
    end

    get "/assets/style.css" do
      conn
      |> Plug.Conn.put_resp_content_type("text/css")
      |> Plug.Conn.put_resp_header("cache-control", "public, max-age=31536000, immutable")
      |> Plug.Conn.send_resp(200, Assets.css())
    end

    get "/assets/logo.png" do
      conn
      |> Plug.Conn.put_resp_content_type("image/png")
      |> Plug.Conn.put_resp_header("cache-control", "public, max-age=31536000, immutable")
      |> Plug.Conn.send_resp(200, Assets.logo_png())
    end

    match _ do
      send_resp(conn, 404, "Not found")
    end

    # ---- helpers ---------------------------------------------------------

    defp html(conn, iodata) do
      conn
      |> Plug.Conn.put_resp_content_type("text/html")
      |> Plug.Conn.send_resp(200, IO.iodata_to_binary(iodata))
    end

    # When mounted via `forward "/palette", ...`, Plug sets
    # script_name. Rebuild the base URL from it so link hrefs
    # resolve correctly whether mounted at / or at /palette.
    defp base_path(%Plug.Conn{script_name: []}) do
      ""
    end

    defp base_path(%Plug.Conn{script_name: segments}) do
      "/" <> Enum.join(segments, "/")
    end

    defp parse_params(params, :tonal) do
      %{
        seed: resolve_seed(params, "#3b82f6"),
        hue_drift: truthy?(Map.get(params, "hue_drift")),
        gamut: gamut_atom(Map.get(params, "gamut")) || :SRGB,
        chroma_ceiling: number_default(Map.get(params, "chroma_ceiling"), 1.0),
        name:
          Map.get(params, "name")
          |> blank_default(nil)
      }
    end

    defp parse_params(params, :theme) do
      %{
        seed: resolve_seed(params, "#3b82f6"),
        scheme: atom_default(Map.get(params, "scheme"), [:light, :dark], :light)
      }
    end

    defp parse_params(params, :contrast) do
      %{
        seed: resolve_seed(params, "#3b82f6"),
        background:
          Map.get(params, "background")
          |> blank_default("white"),
        metric: atom_default(Map.get(params, "metric"), [:wcag, :apca], :wcag)
      }
    end

    defp parse_params(params, :scale) do
      %{
        seed: resolve_seed(params, "#3b82f6"),
        background: resolve_bg(params, "white"),
        metric: atom_default(Map.get(params, "metric"), [:wcag, :apca], :wcag),
        ratio: number_default(Map.get(params, "ratio"), 4.5),
        apart: number_default(Map.get(params, "apart"), 500),
        hue_drift: truthy?(Map.get(params, "hue_drift"))
      }
    end

    # The gamut form has two cases to handle:
    #
    # - First render (or fresh link): no `gamut[]` params at all.
    #   Fall back to the default set (sRGB + P3).
    # - Any submit from the form: `submitted` hidden field is set.
    #   Use whatever checkboxes came through, even the empty list
    #   (the user may have explicitly unchecked everything).
    defp parse_params(params, :gamut) do
      gamuts =
        case Map.get(params, "gamut") do
          list when is_list(list) ->
            Enum.map(list, &gamut_atom/1)
            |> Enum.reject(&is_nil/1)

          _ ->
            nil
        end

      gamuts =
        cond do
          is_nil(gamuts) and Map.has_key?(params, "submitted") -> []
          is_nil(gamuts) -> [:SRGB, :P3_D65]
          true -> gamuts
        end

      %{
        seed: resolve_seed(params, "#3b82f6"),
        projection: atom_default(Map.get(params, "projection"), [:xy, :uv], :uv),
        gamuts: gamuts,
        planckian: truthy?(Map.get(params, "planckian")),
        overlay_seed: checkbox_default(params, "overlay_seed", true),
        overlay_palette: checkbox_default(params, "overlay_palette", true),
        palette_gamut: gamut_atom(Map.get(params, "palette_gamut")) || :SRGB,
        palette_chroma_ceiling: number_default(Map.get(params, "palette_chroma_ceiling"), 1.0)
      }
    end

    # The sort view: textarea of colours plus strategy knobs.
    # The textarea can ride in the URL for sharing, but realistically
    # most users will submit via the form each time.
    defp parse_params(params, :sort) do
      %{
        seed: resolve_seed(params, "#3b82f6"),
        colors:
          Map.get(params, "colors")
          |> blank_default(SortView.default_colors_text()),
        strategy:
          atom_default(
            Map.get(params, "strategy"),
            [:hue_lightness, :stepped_hue, :lightness],
            :hue_lightness
          ),
        chroma_threshold: number_default(Map.get(params, "chroma_threshold"), 0.02),
        hue_origin: number_default(Map.get(params, "hue_origin"), 15.0),
        grays: atom_default(Map.get(params, "grays"), [:before, :after, :exclude], :before),
        buckets: integer_default(Map.get(params, "buckets"), 8)
      }
    end

    defp parse_params(params, :spectrum) do
      %{
        seed: resolve_seed(params, "#3b82f6"),
        colors:
          Map.get(params, "colors")
          |> blank_default(SpectrumView.default_colors_text()),
        bin_width: number_default(Map.get(params, "bin_width"), 4.0),
        chroma_threshold: number_default(Map.get(params, "chroma_threshold"), 0.02),
        hue_origin: number_default(Map.get(params, "hue_origin"), 15.0)
      }
    end

    defp integer_default(nil, default) do
      default
    end

    defp integer_default("", default) do
      default
    end

    defp integer_default(value, default) when byte_size(value) <= @max_number_bytes do
      case Integer.parse(value) do
        {n, ""} -> n
        _ -> default
      end
    end

    defp integer_default(_, default) do
      default
    end

    # A checkbox that defaults to `default_on` on fresh page loads
    # but respects an explicit unchecked state after a form
    # submission. We rely on the form's hidden `submitted` field
    # to distinguish "never submitted" (fall back to default) from
    # "submitted without this checkbox" (user unchecked it).
    defp checkbox_default(params, key, default_on) do
      case Map.get(params, key) do
        nil -> not Map.has_key?(params, "submitted") and default_on
        value -> truthy?(value)
      end
    end

    @gamut_atoms %{
      "SRGB" => :SRGB,
      "P3_D65" => :P3_D65,
      "Rec2020" => :Rec2020,
      "Adobe" => :Adobe,
      "ProPhoto" => :ProPhoto
    }

    defp gamut_atom(name) when is_binary(name) do
      Map.get(@gamut_atoms, name)
    end

    defp gamut_atom(_) do
      nil
    end

    defp resolve_bg(params, default) do
      text =
        Map.get(params, "background")
        |> nilify_blank()

      picker =
        Map.get(params, "bg_picker")
        |> nilify_blank()

      initial =
        Map.get(params, "bg_picker_initial")
        |> nilify_blank()

      cond do
        not is_nil(text) and text != initial -> text
        not is_nil(picker) -> picker
        not is_nil(text) -> text
        true -> default
      end
    end

    defp number_default(nil, default) do
      default
    end

    defp number_default("", default) do
      default
    end

    defp number_default(value, default) when byte_size(value) <= @max_number_bytes do
      case Float.parse(value) do
        {f, rest} when is_channel(f) and byte_size(rest) <= 2 -> f
        _ -> default
      end
    end

    defp number_default(_, default) do
      default
    end

    # The form has two inputs for `seed`: the native <input
    # type="color"> (name="seed_picker") and a free-text field
    # (name="seed"). A hidden "seed_picker_initial" records what
    # the picker was pre-set to at render time.
    #
    # Precedence rule: the text field wins if it is non-empty
    # AND its value differs from the picker's initial hex. That
    # way typing `rebeccapurple` overrides the picker, but just
    # clicking the picker to change colour also works (text
    # field stayed at the initial hex, so we fall through to the
    # picker's new value).
    defp resolve_seed(params, default) do
      text =
        Map.get(params, "seed")
        |> nilify_blank()

      picker =
        Map.get(params, "seed_picker")
        |> nilify_blank()

      initial =
        Map.get(params, "seed_picker_initial")
        |> nilify_blank()

      cond do
        not is_nil(text) and text != initial -> text
        not is_nil(picker) -> picker
        not is_nil(text) -> text
        true -> default
      end
    end

    defp nilify_blank(nil) do
      nil
    end

    defp nilify_blank("") do
      nil
    end

    defp nilify_blank(value) do
      value
    end

    defp blank_default(nil, default) do
      default
    end

    defp blank_default("", default) do
      default
    end

    defp blank_default(value, _) do
      value
    end

    defp truthy?(nil) do
      false
    end

    defp truthy?("0") do
      false
    end

    defp truthy?("false") do
      false
    end

    defp truthy?(_) do
      true
    end

    defp atom_default(nil, _allowed, default) do
      default
    end

    # Matches the request string against the allowed atoms' names, so
    # no atom is looked up or created from request input.
    defp atom_default(value, allowed, default) when is_binary(value) do
      Enum.find(allowed, default, &(Atom.to_string(&1) == value))
    end

    defp atom_default(_, _, default) do
      default
    end
  end
end
