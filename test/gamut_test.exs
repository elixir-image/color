defmodule Color.GamutTest do
  use ExUnit.Case, async: true

  alias Color.Gamut

  describe "to_gamut/3 options" do
    test "an unknown option or a non-keyword list is an error" do
      assert {:error, %Color.InvalidArgumentError{argument: :option, value: :bogus}} =
               Gamut.to_gamut("red", :SRGB, bogus: 1)

      assert {:error, %Color.InvalidArgumentError{argument: :options}} =
               Gamut.to_gamut("red", :SRGB, :clip)
    end

    test "an unknown method is an error" do
      assert {:error, %Color.UnknownGamutMethodError{method: :bogus}} =
               Gamut.to_gamut("red", :SRGB, method: :bogus)
    end

    test "each method maps an out-of-gamut color into the gamut" do
      for method <- [:clip, :oklch] do
        assert {:ok, mapped} =
                 Gamut.to_gamut(%Color.Oklch{l: 0.7, c: 0.4, h: 150.0}, :SRGB, method: method)

        assert Gamut.in_gamut?(mapped, :SRGB)
      end
    end
  end
end
