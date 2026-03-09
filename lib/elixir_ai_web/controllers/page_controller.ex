defmodule ElixirAiWeb.PageController do
  use ElixirAiWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
