defmodule Color.CAM16UCSTest do
  use ExUnit.Case, async: true

  alias Color.CAM16UCS

  @xyz %Color.XYZ{x: 0.2, y: 0.3, z: 0.4, illuminant: :D65, observer_angle: 2}

  describe "viewing conditions" do
    test "the named surrounds are the CIE values" do
      for {name, tuple} <- [
            average: {1.0, 0.69, 1.0},
            dim: {0.9, 0.59, 0.9},
            dark: {0.8, 0.525, 0.8}
          ] do
        assert CAM16UCS.from_xyz(@xyz, surround: name) == CAM16UCS.from_xyz(@xyz, surround: tuple)
      end

      assert CAM16UCS.from_xyz(@xyz, surround: :average) == CAM16UCS.from_xyz(@xyz)
    end

    test "a color round-trips under the same non-default conditions" do
      options = [surround: :dim, la: 200.0, yb: 18.0, xyz_w: {96.42, 100.0, 82.51}]

      assert {:ok, ucs} = CAM16UCS.from_xyz(@xyz, options)
      assert {:ok, xyz} = CAM16UCS.to_xyz(ucs, options)

      assert_in_delta xyz.x, @xyz.x, 1.0e-9
      assert_in_delta xyz.y, @xyz.y, 1.0e-9
      assert_in_delta xyz.z, @xyz.z, 1.0e-9
    end

    test "an invalid option value is an error from both directions" do
      ucs = %CAM16UCS{j: 50.0, a: 1.0, b: 1.0}

      for {options, argument} <- [
            {[surround: :dusk], :surround},
            {[surround: {1.0, :a, 1.0}], :surround},
            {[surround: {0.0, 0.69, 1.0}], :surround},
            {[surround: [1.0, 0.69, 1.0]], :surround},
            {[la: 0], :la},
            {[la: -4.0], :la},
            {[la: "4"], :la},
            {[yb: 0.0], :yb},
            {[yb: nil], :yb},
            {[xyz_w: {95.047, 0.0, 108.883}], :xyz_w},
            {[xyz_w: {:a, 100.0, 100.0}], :xyz_w},
            {[xyz_w: nil], :xyz_w},
            {[bogus: 1], :option},
            {:not_a_list, :options}
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 CAM16UCS.from_xyz(@xyz, options)

        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 CAM16UCS.to_xyz(ucs, options)
      end
    end
  end

  describe "to_xyz/2 with an unbounded inverse" do
    test "returns an error rather than raising" do
      for color <- [
            %CAM16UCS{j: 50.0, a: 1.0e5, b: 0.0},
            %CAM16UCS{j: 1.7 / 0.007, a: 1.0, b: 1.0}
          ] do
        assert {:error, %Color.InvalidColorError{}} = CAM16UCS.to_xyz(color)
      end
    end

    test "a vanishing chroma is the achromatic limit" do
      assert {:ok, %Color.XYZ{}} = CAM16UCS.to_xyz(%CAM16UCS{j: 50.0, a: 1.0e-300, b: 0.0})
    end
  end
end
