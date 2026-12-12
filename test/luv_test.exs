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
end
