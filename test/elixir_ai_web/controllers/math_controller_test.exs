defmodule ElixirAiWeb.MathControllerTest do
  use ElixirAiWeb.ConnCase, async: true

  test "POST /api/math returns a solved result", %{conn: conn} do
    conn = post(conn, ~p"/api/math", %{query: "2 plus 2 * 5"})
    response = json_response(conn, 200)

    assert response["data"]["provider"] == "native"
    assert response["data"]["answer"] == "12"
    assert response["data"]["problem"]["operation"] == "evaluate"
  end

  test "POST /api/math validates presence of query", %{conn: conn} do
    conn = post(conn, ~p"/api/math", %{})
    response = json_response(conn, 422)

    assert response["error"] == "Missing query parameter."
  end
end
