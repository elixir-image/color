defmodule Color.LuvTest do
  use ExUnit.Case, async: true

  describe "to_xyz/2 options" do
    test "an unknown option or a non-keyword list is an error" do
      luv = %Color.Luv{l: 50.0, u: 10.0, v: -10.0}

      assert {:error, %Color.InvalidArgumentError{argument: :option, value: :bogus}} =
               Color.Luv.to_xyz(luv, bogus: 1)

      assert {:error, %Color.InvalidArgumentError{argument: :options}} =
               Color.Luv.to_xyz(luv, :D50)
    end

    test ":illuminant and :observer_angle override the struct's white" do
      luv = %Color.Luv{l: 50.0, u: 10.0, v: -10.0}

      assert {:ok, %Color.XYZ{illuminant: :D50, observer_angle: 10}} =
               Color.Luv.to_xyz(luv, illuminant: :D50, observer_angle: 10)
    end
  end

  describe "to_xyz/2 with a v' of zero" do
    test "returns an error rather than dividing by zero" do
      # v = -13 L v0 makes v' zero for the D65 white.
      luv = %Color.Luv{l: 50.0, u: 10.0, v: 0.0}
      {:ok, [xr, yr, zr]} = Color.Tristimulus.tristimulus(:D65, 2)
      v0 = 9 * yr / (xr + 15 * yr + 3 * zr)
      color = %{luv | v: -13 * 50.0 * v0}

      assert {:error, %Color.InvalidColorError{}} = Color.Luv.to_xyz(color)
    end

    test "a huge u no longer divides by zero" do
      assert {:ok, %Color.XYZ{}} = Color.Luv.to_xyz(%Color.Luv{l: 1.0e-9, u: 1.0e15, v: 1.0})
    end
  end
end
