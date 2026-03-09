defmodule ElixirAiWeb.PageControllerTest do
  use ElixirAiWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    html = html_response(conn, 200)

    assert html =~ "Run the pipeline"
    assert html =~ "Phoenix + SymPy + NVIDIA NIM"
  end
end
