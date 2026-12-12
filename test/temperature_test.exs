defmodule Color.TemperatureTest do
  use ExUnit.Case, async: true

  alias Color.Temperature

  describe "cct/1" do
    test "black and other colors with no luminance have no temperature" do
      for color <- ["black", "#000000", %Color.XYZ{x: 0.0, y: 0.0, z: 0.0}] do
        assert {:error, %Color.InvalidArgumentError{argument: :color}} = Temperature.cct(color)
      end
    end

    test "a dark but not black color still has a temperature" do
      assert_in_delta Temperature.cct("#010101"), 6503.0, 1.0
    end

    test "the chromaticity at the formula's pole is an error" do
      assert {:error, %Color.InvalidArgumentError{argument: :chromaticity}} =
               Temperature.cct({0.3, 0.1858})
    end

    test "an invalid color is an error" do
      assert {:error, %Color.UnknownColorNameError{}} = Temperature.cct("not-a-color")
    end
  end
end
