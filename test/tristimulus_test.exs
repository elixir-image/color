defmodule Color.TristimulusTest do
  use ExUnit.Case, async: true

  alias Color.Tristimulus

  describe "validate_illuminant/1 with a name string" do
    test "resolves illuminant and alias names in any case and separator" do
      for {name, illuminant} <- [
            {"d65", :D65},
            {"D50", :D50},
            {"f11", :F11},
            {"p3-d65", :D65},
            {"P3 D65", :D65}
          ] do
        assert Tristimulus.validate_illuminant(name) == {:ok, illuminant}
      end
    end

    test "an unknown name is an error, whether or not an atom of that name exists" do
      for name <- ["bogus", "", "ok", "error", "nil", "d99"] do
        assert {:error, %Color.UnknownIlluminantError{illuminant: ^name}} =
                 Tristimulus.validate_illuminant(name)
      end
    end
  end
end
