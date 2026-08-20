defmodule GitherbTest do
  use ExUnit.Case
  doctest Githerb

  test "greets the world" do
    assert Githerb.hello() == :world
  end
end
