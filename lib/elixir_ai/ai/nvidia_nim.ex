defmodule ElixirAi.AI.NvidiaNim do
  @moduledoc false

  def status do
    if api_key() do
      %{
        id: "nvidia_nim",
        name: "NVIDIA NIM",
        available: true,
        detail: "Natural-language fallback enabled via #{model()}."
      }
    else
      %{
        id: "nvidia_nim",
        name: "NVIDIA NIM",
        available: false,
        detail: "Set NVIDIA_NIM_API_KEY to enable NLP math parsing."
      }
    end
  end

  def available?, do: is_binary(api_key()) and api_key() != ""

  def interpret(query) do
    if available?() do
      case Req.post(
             url: "#{base_url()}/chat/completions",
             headers: [
               {"authorization", "Bearer #{api_key()}"},
               {"content-type", "application/json"}
             ],
             json: request_payload(query),
             retry: false,
             receive_timeout: 20_000
           ) do
        {:ok, %Req.Response{status: 200, body: body}} ->
          parse_completion(body)

        {:ok, %Req.Response{status: status, body: body}} ->
          {:error, "NVIDIA NIM returned #{status}: #{extract_error(body)}"}

        {:error, error} ->
          {:error, Exception.message(error)}
      end
    else
      {:skip, "NVIDIA NIM is not configured."}
    end
  end

  defp request_payload(query) do
    %{
      model: model(),
      temperature: 0.1,
      max_tokens: 250,
      messages: [
        %{
          role: "system",
          content:
            "You convert natural-language math requests into JSON only. " <>
              "Return exactly one JSON object with keys operation, expression, variable. " <>
              "Allowed operations are evaluate, simplify, differentiate, integrate, solve, factor, expand. " <>
              "Use null for variable when not needed. Do not include markdown or prose."
        },
        %{
          role: "user",
          content: query
        }
      ]
    }
  end

  defp parse_completion(body) do
    content =
      get_in(body, ["choices", Access.at(0), "message", "content"]) ||
        get_in(body, ["choices", Access.at(0), "text"])

    with {:ok, decoded} <- decode_json_payload(content) do
      {:ok, decoded}
    else
      _ -> {:error, "NVIDIA NIM did not return parseable JSON."}
    end
  end

  defp decode_json_payload(content) when is_binary(content) do
    case Jason.decode(content) do
      {:ok, decoded} ->
        {:ok, decoded}

      _ ->
        case Regex.run(~r/\{.*\}/s, content) do
          [json | _rest] -> Jason.decode(json)
          _ -> {:error, :no_json_found}
        end
    end
  end

  defp decode_json_payload(_content), do: {:error, :unexpected_payload}

  defp extract_error(%{"error" => %{"message" => message}}), do: message
  defp extract_error(%{"error" => message}) when is_binary(message), do: message
  defp extract_error(body), do: inspect(body)

  defp api_key do
    Application.get_env(:elixir_ai, :math_backends, [])[:nvidia_nim_api_key]
  end

  defp model do
    Application.get_env(:elixir_ai, :math_backends, [])[:nvidia_nim_model] ||
      "mistralai/mathstral-7b-v0.1"
  end

  defp base_url do
    Application.get_env(:elixir_ai, :math_backends, [])[:nvidia_nim_base_url] ||
      "https://integrate.api.nvidia.com/v1"
  end
end
