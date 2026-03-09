defmodule ElixirAiWeb.MathController do
  use ElixirAiWeb, :controller

  alias ElixirAi.Math.Engine

  def create(conn, %{"query" => query}) do
    case Engine.solve(query) do
      {:ok, result} ->
        json(conn, %{data: result})

      {:error, %{message: message, steps: steps}} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: message, steps: steps})
    end
  end

  def create(conn, _params) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{error: "Missing query parameter."})
  end
end
