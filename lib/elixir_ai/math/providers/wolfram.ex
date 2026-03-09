defmodule ElixirAi.Math.Providers.Wolfram do
  @moduledoc false

  alias ElixirAi.Math.Problem

  def status do
    if app_id() do
      %{
        id: "wolfram",
        name: "Wolfram",
        available: true,
        detail: "Short-answer fallback is configured."
      }
    else
      %{
        id: "wolfram",
        name: "Wolfram",
        available: false,
        detail: "Set WOLFRAM_APP_ID to enable external fallback answers."
      }
    end
  end

  def solve(%Problem{} = problem) do
    if app_id() do
      query = wolfram_query(problem)

      case Req.get(
             url: "#{base_url()}/v1/result",
             params: [appid: app_id(), i: query],
             headers: [{"accept", "text/plain"}],
             retry: false,
             receive_timeout: 15_000
           ) do
        {:ok, %Req.Response{status: 200, body: body}} ->
          {:ok,
           %{
             provider: "wolfram",
             output: String.trim(to_string(body)),
             latex: nil,
             details: %{input: query}
           }}

        {:ok, %Req.Response{status: status, body: body}} ->
          {:error, "Wolfram returned #{status}: #{String.trim(to_string(body))}"}

        {:error, error} ->
          {:error, Exception.message(error)}
      end
    else
      {:skip, "WOLFRAM_APP_ID is not configured."}
    end
  end

  defp base_url do
    Application.get_env(:elixir_ai, :math_backends, [])[:wolfram_base_url] ||
      "https://api.wolframalpha.com"
  end

  defp app_id do
    Application.get_env(:elixir_ai, :math_backends, [])[:wolfram_app_id]
  end

  defp wolfram_query(%Problem{operation: "evaluate", expression: expression}), do: expression

  defp wolfram_query(%Problem{operation: "simplify", expression: expression}),
    do: "simplify #{expression}"

  defp wolfram_query(%Problem{operation: "factor", expression: expression}),
    do: "factor #{expression}"

  defp wolfram_query(%Problem{operation: "expand", expression: expression}),
    do: "expand #{expression}"

  defp wolfram_query(%Problem{
         operation: "differentiate",
         expression: expression,
         variable: variable
       }) do
    "differentiate #{expression} with respect to #{variable || "x"}"
  end

  defp wolfram_query(%Problem{operation: "integrate", expression: expression, variable: variable}) do
    "integrate #{expression} with respect to #{variable || "x"}"
  end

  defp wolfram_query(%Problem{operation: "solve", expression: expression, variable: variable}) do
    "solve #{expression} for #{variable || "x"}"
  end
end
