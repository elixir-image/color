defmodule Color.LabTest do
  use ExUnit.Case, async: true

  describe "to_xyz/2 options" do
    test "an unknown option or a non-keyword list is an error" do
      lab = %Color.Lab{l: 50.0, a: 10.0, b: -10.0}

      assert {:error, %Color.InvalidArgumentError{argument: :option, value: :bogus}} =
               Color.Lab.to_xyz(lab, bogus: 1)

      assert {:error, %Color.InvalidArgumentError{argument: :options}} =
               Color.Lab.to_xyz(lab, :D50)
    end

    test ":illuminant and :observer_angle override the struct's white" do
      lab = %Color.Lab{l: 50.0, a: 10.0, b: -10.0}

      assert {:ok, %Color.XYZ{illuminant: :D50, observer_angle: 10}} =
               Color.Lab.to_xyz(lab, illuminant: :D50, observer_angle: 10)

      assert {:error, %Color.UnknownIlluminantError{}} = Color.Lab.to_xyz(lab, illuminant: :D99)
    end
  end
end
