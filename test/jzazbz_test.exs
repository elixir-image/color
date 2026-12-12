defmodule Color.JzAzBzTest do
  use ExUnit.Case, async: true

  @xyz %Color.XYZ{x: 0.2, y: 0.3, z: 0.4, illuminant: :D65, observer_angle: 2}

  describe "options" do
    test "a color round-trips at a non-default reference luminance" do
      assert {:ok, jz} = Color.JzAzBz.from_xyz(@xyz, reference_luminance: 1000)
      assert {:ok, xyz} = Color.JzAzBz.to_xyz(jz, reference_luminance: 1000)
      assert_in_delta xyz.y, @xyz.y, 1.0e-9
    end

    test "an invalid option is an error from both directions" do
      jz = %Color.JzAzBz{jz: 0.1, az: 0.0, bz: 0.0}

      for {options, argument} <- [
            {[reference_luminance: 0], :reference_luminance},
            {[reference_luminance: -100], :reference_luminance},
            {[reference_luminance: "100"], :reference_luminance},
            {[bogus: 1], :option},
            {:not_a_list, :options}
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 Color.JzAzBz.from_xyz(@xyz, options)

        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 Color.JzAzBz.to_xyz(jz, options)
      end
    end
  end

  describe "to_xyz/2 outside the PQ range" do
    test "returns an error rather than raising" do
      for color <- [
            %Color.JzAzBz{jz: 0.1, az: 100.0, bz: 0.0},
            %Color.JzAzBz{jz: 0.1, az: 0.0, bz: -10.0},
            %Color.JzAzBz{jz: -1.0e15, az: -1.0e15, bz: -1.0e15}
          ] do
        assert {:error, %Color.InvalidColorError{}} = Color.JzAzBz.to_xyz(color)
        assert {:error, %Color.InvalidColorError{}} = Color.convert(color, Color.SRGB)
      end
    end

    test "returns an error for a :reference_luminance outside [1.0e-15, 1.0e15]" do
      color = %Color.JzAzBz{jz: 0.1, az: 0.0, bz: 0.0}

      for ref <- [1.0e-300, 1.0e300, 0, -1] do
        assert {:error, %Color.InvalidArgumentError{argument: :reference_luminance}} =
                 Color.JzAzBz.to_xyz(color, reference_luminance: ref)
      end
    end
  end
end
