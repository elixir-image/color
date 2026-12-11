defmodule Color.MixProject do
  use Mix.Project

  @version "1.3.0"

  def project do
    [
      app: :color,
      version: @version,
      name: "Color",
      description: description(),
      elixir: "~> 1.17",
      package: package(),
      docs: docs(),
      dialyzer: dialyzer(),
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  defp dialyzer do
    [
      plt_add_apps: [:mix],
      plt_core_path: "_build/#{Mix.env()}",
      flags: [
        :error_handling,
        :unknown,
        :unmatched_returns,
        :extra_return,
        :missing_return
      ]
    ]
  end

  def description do
    """
    A comprehensive color library: 21 color spaces,
    chromatic adaptation, ICC rendering intents, ΔE2000 / WCAG / APCA
    contrast, gamut mapping, color mixing and gradients, blend modes,
    color harmonies, color temperature, spectral pipeline, and a
    full CSS Color 4 / 5 parser. Zero runtime dependencies.
    """
  end

  defp package do
    [
      maintainers: ["Kip Cole"],
      licenses: ["Apache-2.0"],
      links: links(),
      source_url: "https://github.com/elixir-image/color",
      files: [
        "lib",
        "logo.png",
        "mix.exs",
        "README.md",
        "CHANGELOG.md",
        "LICENSE*"
      ]
    ]
  end

  def links do
    %{
      "GitHub" => "https://github.com/elixir-image/color",
      "Readme" => "https://github.com/elixir-image/color/blob/v#{@version}/README.md",
      "Changelog" => "https://github.com/elixir-image/color/blob/v#{@version}/CHANGELOG.md"
    }
  end

  def docs do
    [
      source_ref: "v#{@version}",
      main: "readme",
      logo: "logo.png",
      extras: [
        "README.md",
        "guides/palettes.md",
        "guides/visualizer.md",
        "guides/integrations.md",
        "LICENSE.md",
        "CHANGELOG.md"
      ],
      assets: %{"guides/images" => "images"},
      groups_for_extras: [
        Guides: ~r{guides/.*\.md}
      ],
      formatters: ["html", "markdown"],
      groups_for_modules: groups_for_modules(),
      skip_undefined_reference_warnings_on: ["CHANGELOG.md"]
    ]
  end

  def groups_for_modules do
    [
      "Color Spaces": [
        Color.Behaviour,
        Color.AdobeRGB,
        Color.AppleRGB,
        Color.CAM16UCS,
        Color.CMYK,
        Color.HPLuv,
        Color.HSL,
        Color.HSLuv,
        Color.HSV,
        Color.ICtCp,
        Color.IPT,
        Color.JzAzBz,
        Color.Lab,
        Color.LCHab,
        Color.LCHuv,
        Color.Luv,
        Color.Oklab,
        Color.Oklch,
        Color.Rec2020,
        Color.RGB,
        Color.SRGB,
        Color.XyY,
        Color.XYZ,
        Color.YCbCr
      ],
      "Color Operations": [
        Color.Mix,
        Color.Blend,
        Color.Harmony,
        Color.Contrast,
        Color.Distance,
        Color.Gamut
      ],
      Colorimetry: [
        Color.Spectral,
        Color.Temperature,
        Color.Tristimulus,
        Color.ChromaticAdaptation
      ],
      Sigil: [Color.Sigil],
      "CSS Colors": [
        Color.CSS,
        Color.CSS.Names,
        Color.CSS.Tokenizer,
        Color.CSS.Calc
      ],
      "Conversion Math": ~r/Color.Conversion/,
      ANSI: [Color.ANSI],
      LED: ~r/Color\.LED/,
      Palettes: [
        Color.Palette,
        Color.Palette.Tonal,
        Color.Palette.Theme,
        Color.Palette.Contrast,
        Color.Palette.ContrastScale,
        Color.Palette.Sort,
        Color.Palette.Summarize,
        Color.Palette.Cluster,
        Color.Palette.KMeans
      ],
      Visualizer: ~r/Color\.Palette\.Visualizer/,
      "Design Tokens": [Color.DesignTokens],
      Materials: [Color.Material],
      "Gamut Diagrams": [Color.Gamut.Diagram, Color.Gamut.SVG],
      ICC: ~r/Color\.ICC/,
      Exceptions: ~r/Color\.([A-Z]\w*\.)*[A-Z]\w*Error$/,
      Helpers: [
        Color.Types,
        Color.HSLuv.Gamut,
        Color.RGB.WorkingSpace,
        Color.Spectral.Tables
      ]
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      # Optional — only required if the caller uses
      # Color.Palette.Visualizer. Declared as optional so the core
      # library keeps its zero-runtime-deps story.
      {:plug, "~> 1.15", optional: true},
      {:bandit, "~> 1.5", optional: true},
      {:ex_doc, "~> 0.32", only: [:dev, :release], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:benchee, "~> 1.3", only: [:dev], runtime: false},
      {:stream_data, "~> 1.1", only: [:test], runtime: false}
    ] ++ maybe_json_polyfill()
  end

  # json_polyfill (the EEP 68 :json module for OTP 26) is for this
  # project's own builds only; OTP 26 consumers add it themselves (see
  # README). Unscoped, a project using Color as a path or git dependency
  # on OTP 26 fails with "Unknown dependency json_polyfill": this file is
  # read again once the polyfill is loaded, and the condition then drops it.
  defp maybe_json_polyfill do
    if Code.ensure_loaded?(:json) do
      []
    else
      [{:json_polyfill, "~> 0.2 or ~> 1.0", only: [:dev, :test]}]
    end
  end
end
