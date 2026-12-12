defmodule Color.SpectralTest do
  use ExUnit.Case, async: true

  alias Color.Spectral
  alias Color.Spectral.Tables

  defp flat(value) do
    %Spectral{wavelengths: Tables.wavelengths(), values: List.duplicate(value, 81)}
  end

  defp short do
    %Spectral{wavelengths: Tables.wavelengths(), values: List.duplicate(0.5, 80)}
  end

  describe "to_xyz/2 rejects a spectrum it cannot integrate" do
    test "a zero spectrum, or one with no power in 380–780 nm" do
      assert {:error, %Color.InvalidArgumentError{argument: :spd}} = Spectral.to_xyz(flat(0.0))

      assert {:error, %Color.InvalidArgumentError{argument: :spd}} =
               Spectral.to_xyz(%Spectral{wavelengths: [900, 1000], values: [1.0, 1.0]})
    end

    test "empty or missing wavelengths and values" do
      for spd <- [
            %Spectral{wavelengths: [], values: []},
            %Spectral{},
            %Spectral{wavelengths: [500], values: nil}
          ] do
        assert {:error, %Color.InvalidArgumentError{argument: :spd}} = Spectral.to_xyz(spd)
      end
    end

    test "wavelengths and values of different lengths" do
      assert {:error, %Color.InvalidArgumentError{argument: :values}} = Spectral.to_xyz(short())
    end

    test "a value or wavelength that is not a number" do
      assert {:error, %Color.InvalidArgumentError{argument: :values, value: "x"}} =
               Spectral.to_xyz(%Spectral{wavelengths: [400, 500], values: [1.0, "x"]})

      assert {:error, %Color.InvalidArgumentError{argument: :wavelengths, value: nil}} =
               Spectral.to_xyz(%Spectral{wavelengths: [400, nil], values: [1.0, 1.0]})
    end

    test "wavelengths that do not increase" do
      for wavelengths <- [[500, 400], [400, 400]] do
        assert {:error, %Color.InvalidArgumentError{argument: :wavelengths}} =
                 Spectral.to_xyz(%Spectral{wavelengths: wavelengths, values: [1.0, 1.0]})
      end
    end

    test "something that is not a spectrum" do
      for value <- [nil, :d65, %{wavelengths: [400], values: [1.0]}] do
        assert {:error, %Color.InvalidArgumentError{argument: :spd}} = Spectral.to_xyz(value)
      end
    end
  end

  describe "to_xyz/2 options" do
    test "a bad observer is an error" do
      for observer <- [5, "2", nil] do
        assert {:error, %Color.InvalidArgumentError{argument: :observer}} =
                 Spectral.to_xyz(Spectral.illuminant(:D65), observer: observer)
      end
    end

    test "an unknown illuminant tag is an error" do
      assert {:error, %Color.UnknownIlluminantError{illuminant: :D99}} =
               Spectral.to_xyz(Spectral.illuminant(:D65), illuminant: :D99)
    end

    test "an illuminant alias tags the result with its illuminant" do
      assert {:ok, %Color.XYZ{illuminant: :D65}} =
               Spectral.to_xyz(Spectral.illuminant(:D65), illuminant: :P3_D65)
    end

    test "an unknown option or a non-keyword list is an error" do
      assert {:error, %Color.InvalidArgumentError{argument: :option, value: :bogus}} =
               Spectral.to_xyz(Spectral.illuminant(:D65), bogus: 1)

      assert {:error, %Color.InvalidArgumentError{argument: :options}} =
               Spectral.to_xyz(Spectral.illuminant(:D65), :nope)
    end

    test "the 10° observer integrates" do
      assert {:ok, %Color.XYZ{observer_angle: 10, y: 1.0}} =
               Spectral.to_xyz(Spectral.illuminant(:D65), observer: 10)
    end
  end

  describe "reflectance_to_xyz/3" do
    test "a zero reflectance is black" do
      assert {:ok, %Color.XYZ{x: +0.0, y: +0.0, z: +0.0}} =
               Spectral.reflectance_to_xyz(flat(0.0), :A)
    end

    test "an unknown illuminant is an error, not a KeyError" do
      for illuminant <- [:D75, :d65, "D65", nil] do
        assert {:error, %Color.UnknownIlluminantError{illuminant: ^illuminant}} =
                 Spectral.reflectance_to_xyz(flat(0.5), illuminant)
      end
    end

    test "a bad observer or option is an error" do
      assert {:error, %Color.InvalidArgumentError{argument: :observer}} =
               Spectral.reflectance_to_xyz(flat(0.5), :D65, observer: 4)

      assert {:error, %Color.InvalidArgumentError{argument: :option}} =
               Spectral.reflectance_to_xyz(flat(0.5), :D65, illuminant: :A)
    end

    test "a malformed reflectance is an error" do
      assert {:error, %Color.InvalidArgumentError{argument: :values}} =
               Spectral.reflectance_to_xyz(short(), :D65)

      assert {:error, %Color.InvalidArgumentError{argument: :spd}} =
               Spectral.reflectance_to_xyz(nil, :D65)
    end
  end

  describe "metamerism/4" do
    test "returns the error of an invalid sample or illuminant" do
      assert {:error, %Color.InvalidArgumentError{argument: :spd, value: nil}} =
               Spectral.metamerism(flat(0.5), nil, :D65, :A)

      assert {:error, %Color.InvalidArgumentError{argument: :spd, value: nil}} =
               Spectral.metamerism(nil, flat(0.5), :D65, :A)

      assert {:error, %Color.UnknownIlluminantError{illuminant: :Z}} =
               Spectral.metamerism(flat(0.5), flat(0.5), :D65, :Z)

      assert {:error, %Color.InvalidArgumentError{argument: :values}} =
               Spectral.metamerism(flat(0.5), short(), :D65, :A)
    end
  end
end
