defmodule ElixirAi.Math.Engine do
  @moduledoc false

  alias ElixirAi.AI.NvidiaNim
  alias ElixirAi.Math.Interpreter
  alias ElixirAi.Math.Problem
  alias ElixirAi.Math.Providers.{Native, Sympy, Wolfram}

  def solve(query, opts \\ []) do
    notify = Keyword.get(opts, :notify)
    original_query = to_string(query || "")

    {events, _event} =
      record([], notify, :accepted, :info, "Accepted query", truncate(original_query))

    normalized_query = Interpreter.normalize_query(original_query)

    {events, _event} =
      record(events, notify, :normalized, :info, "Normalized query", truncate(normalized_query))

    case parse_problem(original_query, normalized_query, events, notify) do
      {:ok, problem, events} ->
        resolve(problem, events, notify)

      {:error, message, events} ->
        fail(message, events, notify)
    end
  end

  def provider_statuses do
    [
      Native.status(),
      Sympy.status(),
      NvidiaNim.status(),
      Wolfram.status()
    ]
  end

  defp parse_problem(_query, "", events, notify) do
    {events, _event} =
      record(events, notify, :parsed, :error, "Query rejected", "Please enter a math question.")

    {:error, "Please enter a math query.", events}
  end

  defp parse_problem(query, _normalized_query, events, notify) do
    case Interpreter.interpret(query) do
      {:ok, %Problem{} = problem} ->
        {events, _event} =
          record(
            events,
            notify,
            :parsed,
            :success,
            "Rule-based parse succeeded",
            Interpreter.describe_problem(problem)
          )

        {:ok, problem, events}

      {:error, :unparsed} ->
        {events, _event} =
          record(
            events,
            notify,
            :parsed,
            :warning,
            "Rule-based parse stalled",
            "Trying NVIDIA NIM fallback."
          )

        case NvidiaNim.interpret(query) do
          {:ok, attrs} ->
            case Interpreter.from_external(query, attrs) do
              {:ok, %Problem{} = problem} ->
                {events, _event} =
                  record(
                    events,
                    notify,
                    :nim,
                    :success,
                    "NVIDIA NIM returned a structured parse",
                    Interpreter.describe_problem(problem)
                  )

                {:ok, problem, events}

              {:error, reason} ->
                {events, _event} =
                  record(
                    events,
                    notify,
                    :nim,
                    :error,
                    "NVIDIA NIM parse was invalid",
                    reason_to_message(reason)
                  )

                {:error, "The query could not be translated into a valid math expression.",
                 events}
            end

          {:skip, reason} ->
            {events, _event} =
              record(events, notify, :nim, :warning, "NVIDIA NIM unavailable", reason)

            {:error, "I could not parse that query. Try a more explicit math expression.", events}

          {:error, reason} ->
            {events, _event} =
              record(events, notify, :nim, :error, "NVIDIA NIM request failed", reason)

            {:error, "I could not parse that query. Try a more explicit math expression.", events}
        end

      {:error, reason} ->
        {events, _event} =
          record(events, notify, :parsed, :error, "Query parse failed", reason_to_message(reason))

        {:error, reason_to_message(reason), events}
    end
  end

  defp resolve(problem, events, notify) do
    with {:error, reasons, events} <- attempt_providers(problem, events, notify) do
      fail("No math backend could resolve the query. #{Enum.join(reasons, " ")}", events, notify)
    else
      {:ok, result, events} ->
        payload = %{
          query: problem.query,
          problem: Problem.to_map(problem),
          provider: result.provider,
          answer: result.output,
          latex: result.latex,
          details: result.details,
          steps: Enum.reverse(events)
        }

        {events, _event} =
          record(
            events,
            notify,
            :completed,
            :success,
            "Query completed",
            "#{provider_label(result.provider)} produced #{truncate(result.output, 180)}"
          )

        {:ok, %{payload | steps: Enum.reverse(events)}}
    end
  end

  defp attempt_providers(problem, events, notify) do
    providers =
      case problem.operation do
        "evaluate" -> [Native, Sympy, Wolfram]
        _ -> [Sympy, Wolfram]
      end

    Enum.reduce_while(providers, {:error, [], events}, fn provider, {:error, reasons, events} ->
      provider_name = provider_label(provider)

      {events, _event} =
        record(
          events,
          notify,
          :provider,
          :info,
          "Trying #{provider_name}",
          provider_attempt_detail(provider, problem)
        )

      case provider.solve(problem) do
        {:ok, result} ->
          {events, _event} =
            record(
              events,
              notify,
              :provider,
              :success,
              "#{provider_name} succeeded",
              truncate(result.output, 180)
            )

          {:halt, {:ok, result, events}}

        {:skip, reason} ->
          {events, _event} =
            record(events, notify, :provider, :warning, "#{provider_name} skipped", reason)

          {:cont, {:error, [reason | reasons], events}}

        {:error, reason} ->
          {events, _event} =
            record(events, notify, :provider, :error, "#{provider_name} failed", reason)

          {:cont, {:error, [reason | reasons], events}}
      end
    end)
    |> case do
      {:error, reasons, events} -> {:error, Enum.reverse(reasons), events}
      success -> success
    end
  end

  defp fail(message, events, notify) do
    {events, _event} =
      record(events, notify, :completed, :error, "Query failed", truncate(message, 240))

    {:error, %{message: message, steps: Enum.reverse(events)}}
  end

  defp record(events, nil, stage, status, title, detail) do
    event = event(stage, status, title, detail)
    {[event | events], event}
  end

  defp record(events, notify, stage, status, title, detail) when is_function(notify, 1) do
    event = event(stage, status, title, detail)
    notify.(event)
    {[event | events], event}
  end

  defp event(stage, status, title, detail) do
    %{
      id: "evt-#{System.unique_integer([:positive])}",
      stage: to_string(stage),
      status: to_string(status),
      title: title,
      detail: detail,
      inserted_at: DateTime.utc_now() |> DateTime.to_iso8601()
    }
  end

  defp provider_label(ElixirAi.Math.Providers.Native), do: "Native evaluator"
  defp provider_label(ElixirAi.Math.Providers.Sympy), do: "SymPy"
  defp provider_label(ElixirAi.Math.Providers.Wolfram), do: "Wolfram"
  defp provider_label("native"), do: "Native evaluator"
  defp provider_label("sympy"), do: "SymPy"
  defp provider_label("wolfram"), do: "Wolfram"
  defp provider_label(other), do: to_string(other)

  defp provider_attempt_detail(ElixirAi.Math.Providers.Native, %Problem{expression: expression}) do
    "Evaluating #{expression}"
  end

  defp provider_attempt_detail(ElixirAi.Math.Providers.Sympy, %Problem{} = problem) do
    "Running #{problem.operation} through the local symbolic engine."
  end

  defp provider_attempt_detail(ElixirAi.Math.Providers.Wolfram, %Problem{} = problem) do
    "Falling back to external short-answer lookup for #{problem.operation}."
  end

  defp reason_to_message(:blank_query), do: "Please enter a math query."
  defp reason_to_message(:unparsed), do: "The query could not be parsed."

  defp reason_to_message(:invalid_external_operation),
    do: "The AI parser did not return a supported operation."

  defp reason_to_message(:invalid_external_expression),
    do: "The AI parser did not return a usable expression."

  defp reason_to_message(reason) when is_binary(reason), do: reason
  defp reason_to_message(reason), do: "Unexpected failure: #{inspect(reason)}"

  defp truncate(value, limit \\ 120)
  defp truncate(nil, _limit), do: ""

  defp truncate(value, limit) do
    if String.length(value) > limit do
      String.slice(value, 0, limit - 1) <> "…"
    else
      value
    end
  end
end
