defmodule SpedEfdTest do
  use ExUnit.Case, async: true

  doctest SpedEfd

  test "layout_version/0 delegates to the layout" do
    assert SpedEfd.layout_version("020").cod_ver == "020"
  end
end
