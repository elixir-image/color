%{
  configs: [
    %{
      name: "default",
      files: %{
        included: ["lib/", "test/"],
        excluded: []
      },
      strict: true,
      color: true,
      checks: [
        # Module names like `Color.Mix`, `Color.ANSI`, `Color.Spectral` shadow
        # standard library modules when aliased; the library's public API uses
        # these names deliberately, so aliasing noise is not a defect here.
        {Credo.Check.Design.AliasUsage, false}
      ]
    }
  ]
}
