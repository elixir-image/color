defmodule Color.ICtCpTest do
  use ExUnit.Case, async: true

  @xyz %Color.XYZ{x: 0.2, y: 0.3, z: 0.4, illuminant: :D65, observer_angle: 2}

  describe "options" do
    test "a color round-trips with either transfer function" do
      for transfer <- [:pq, :hlg] do
        assert {:ok, ictcp} = Color.ICtCp.from_xyz(@xyz, transfer: transfer)
        assert ictcp.transfer == transfer
        assert {:ok, xyz} = Color.ICtCp.to_xyz(ictcp)
        assert_in_delta xyz.y, @xyz.y, 1.0e-6
      end
    end

    test "an invalid option is an error" do
      ictcp = %Color.ICtCp{i: 0.5, ct: 0.0, cp: 0.0}

      for {options, argument} <- [
            {[transfer: :bogus], :transfer},
            {[reference_luminance: 0], :reference_luminance},
            {[bogus: 1], :option},
            {:not_a_list, :options}
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 Color.ICtCp.from_xyz(@xyz, options)
      end

      for {options, argument} <- [
            {[reference_luminance: 0], :reference_luminance},
            {[transfer: :hlg], :option},
            {:not_a_list, :options}
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: ^argument}} =
                 Color.ICtCp.to_xyz(ictcp, options)
      end
    end
  end
end
