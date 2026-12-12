defmodule Color.Conversion.LindbloomTest do
  use ExUnit.Case, async: true

  alias Color.Conversion.Lindbloom

  # Each curve with its inverse. `pq_compand/1` is not among them: BT.2100
  # defines it for luminance only, and it is zero below zero.
  @curves [
    {&Lindbloom.srgb_compand/1, &Lindbloom.srgb_inverse_compand/1},
    {&Lindbloom.l_star_compand/1, &Lindbloom.l_star_inverse_compand/1},
    {&Lindbloom.rec709_compand/1, &Lindbloom.rec709_inverse_compand/1},
    {&Lindbloom.rec2020_compand/1, &Lindbloom.rec2020_inverse_compand/1},
    {&Lindbloom.hlg_compand/1, &Lindbloom.hlg_inverse_compand/1}
  ]

  @values [1.0e-6, 0.001, 0.01, 0.05, 0.2, 0.5, 1.0, 1.5]

  describe "the transfer functions below zero" do
    test "mirror the value above zero" do
      for {compand, inverse_compand} <- @curves, value <- @values do
        assert compand.(-value) == -compand.(value), inspect({compand, value})

        assert inverse_compand.(-value) == -inverse_compand.(value),
               inspect({inverse_compand, value})
      end
    end

    test "are undone by their inverse" do
      for {compand, inverse_compand} <- @curves, value <- @values do
        assert_in_delta inverse_compand.(compand.(-value)), -value, 1.0e-6, inspect(compand)
      end
    end

    test "are zero at zero" do
      for {compand, _inverse_compand} <- @curves, zero <- [0, 0.0] do
        assert compand.(zero) == 0
      end
    end
  end
end
