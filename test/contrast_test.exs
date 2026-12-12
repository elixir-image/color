defmodule Color.ContrastTest do
  use ExUnit.Case, async: true

  alias Color.Contrast

  describe "pick_contrasting/2" do
    test "an improper candidate list is an error" do
      assert {:error, %Color.InvalidArgumentError{argument: :candidates}} =
               Contrast.pick_contrasting("red", ["white" | "black"])
    end

    test "picks the candidate with the higher contrast" do
      assert {:ok, chosen} = Contrast.pick_contrasting("white")
      assert Color.to_hex(chosen) == {:ok, "#000000"}

      assert {:ok, chosen} = Contrast.pick_contrasting("navy", ["#ffff00", "#0000ff"])
      assert Color.to_hex(chosen) == {:ok, "#ffff00"}
    end

    test "the first of equally contrasting candidates wins" do
      assert {:ok, chosen} = Contrast.pick_contrasting("white", ["black", "#000000"])
      assert Color.to_hex(chosen) == {:ok, "#000000"}
    end

    test "accepts a background and candidates in any space" do
      assert {:ok, chosen} =
               Contrast.pick_contrasting(%Color.Lab{l: 90.0, a: 0.0, b: 0.0}, [
                 %Color.Oklch{l: 0.2, c: 0.0, h: 0.0},
                 "white"
               ])

      assert %Color.SRGB{} = chosen
      assert chosen.r < 0.5
    end

    test "an empty or non-list candidates argument is an error" do
      for candidates <- [[], nil, "white", :white, %{}] do
        assert {:error, %Color.InvalidArgumentError{argument: :candidates}} =
                 Contrast.pick_contrasting("red", candidates)
      end
    end

    test "an unknown candidate is an error" do
      assert {:error, %Color.UnknownColorNameError{name: "not-a-color"}} =
               Contrast.pick_contrasting("red", ["white", "not-a-color"])

      assert {:error, %Color.InvalidColorError{}} =
               Contrast.pick_contrasting("red", [%Color.SRGB{r: "x", g: 0.0, b: 0.0}])
    end

    test "an unknown background is an error" do
      assert {:error, %Color.UnknownColorNameError{}} = Contrast.pick_contrasting("not-a-color")
      assert {:error, _exception} = Contrast.pick_contrasting(nil)
    end
  end
end
