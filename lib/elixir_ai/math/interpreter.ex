defmodule ElixirAi.Math.Interpreter do
  @moduledoc false

  alias ElixirAi.Math.Problem

  @supported_operations ~w(evaluate simplify differentiate integrate solve factor expand)

  @differentiate_patterns [
    ~r/^(?:what is\s+)?(?:the\s+)?(?:derivative|differentiate)\s+of\s+(?<expr>.+?)(?:\s+with\s+respect\s+to\s+(?<var>[a-zA-Z]\w*))?$/i,
    ~r/^differentiate\s+(?<expr>.+?)(?:\s+with\s+respect\s+to\s+(?<var>[a-zA-Z]\w*))?$/i
  ]

  @integrate_patterns [
    ~r/^(?:what is\s+)?(?:the\s+)?(?:integral|integrate)\s+of\s+(?<expr>.+?)(?:\s+with\s+respect\s+to\s+(?<var>[a-zA-Z]\w*))?$/i,
    ~r/^integrate\s+(?<expr>.+?)(?:\s+with\s+respect\s+to\s+(?<var>[a-zA-Z]\w*))?$/i
  ]

  @solve_patterns [
    ~r/^solve\s+(?<expr>.+?)(?:\s+for\s+(?<var>[a-zA-Z]\w*))?$/i,
    ~r/^(?:what is\s+)?(?:the\s+)?solution\s+to\s+(?<expr>.+?)(?:\s+for\s+(?<var>[a-zA-Z]\w*))?$/i
  ]

  @simplify_patterns [
    ~r/^simplify\s+(?<expr>.+)$/i
  ]

  @factor_patterns [
    ~r/^(?:factor|factorise|factorize)\s+(?<expr>.+)$/i
  ]

  @expand_patterns [
    ~r/^expand\s+(?<expr>.+)$/i
  ]

  @expression_rewrites [
    {~r/×/, "*"},
    {~r/÷/, "/"},
    {~r/−/, "-"},
    {~r/π/i, "pi"},
    {~r/\bmultiplied by\b/i, "*"},
    {~r/\bdivided by\b/i, "/"},
    {~r/\bto the power of\b/i, "^"},
    {~r/\braised to\b/i, "^"},
    {~r/\bplus\b/i, "+"},
    {~r/\bminus\b/i, "-"},
    {~r/\btimes\b/i, "*"},
    {~r/\bover\b/i, "/"},
    {~r/\bsquared\b/i, "^2"},
    {~r/\bcubed\b/i, "^3"},
    {~r/\bopen parenthesis\b/i, "("},
    {~r/\bclose parenthesis\b/i, ")"},
    {~r/\bwhat is\b/i, ""},
    {~r/\bcalculate\b/i, ""},
    {~r/\bcompute\b/i, ""},
    {~r/\bevaluate\b/i, ""}
  ]

  @named_math_identifiers ~w(
    abs alpha beta cos delta e exp gamma lambda ln log mu phi pi psi rho sigma sin sqrt tan theta omega
  )

  def supported_operations, do: @supported_operations

  def normalize_query(query) do
    query
    |> to_string()
    |> String.trim()
    |> String.trim_trailing("?")
    |> String.replace(~r/\s+/, " ")
  end

  def interpret(query) do
    normalized_query = normalize_query(query)

    cond do
      normalized_query == "" ->
        {:error, :blank_query}

      captures = match_any(normalized_query, @differentiate_patterns) ->
        {:ok,
         build_problem(
           query,
           normalized_query,
           "differentiate",
           captures["expr"],
           captures["var"]
         )}

      captures = match_any(normalized_query, @integrate_patterns) ->
        {:ok,
         build_problem(query, normalized_query, "integrate", captures["expr"], captures["var"])}

      captures = match_any(normalized_query, @solve_patterns) ->
        {:ok, build_problem(query, normalized_query, "solve", captures["expr"], captures["var"])}

      captures = match_any(normalized_query, @simplify_patterns) ->
        {:ok, build_problem(query, normalized_query, "simplify", captures["expr"], nil)}

      captures = match_any(normalized_query, @factor_patterns) ->
        {:ok, build_problem(query, normalized_query, "factor", captures["expr"], nil)}

      captures = match_any(normalized_query, @expand_patterns) ->
        {:ok, build_problem(query, normalized_query, "expand", captures["expr"], nil)}

      true ->
        expression =
          normalized_query
          |> drop_leading_directive()
          |> prepare_expression()

        if mathy_expression?(expression) do
          {:ok, build_problem(query, normalized_query, "evaluate", expression, nil)}
        else
          {:error, :unparsed}
        end
    end
  end

  def from_external(query, attrs, source \\ :nvidia_nim) do
    normalized_query = normalize_query(query)
    operation = normalize_operation(attrs["operation"] || attrs[:operation])
    expression = attrs["expression"] || attrs[:expression]
    variable = attrs["variable"] || attrs[:variable]

    cond do
      normalized_query == "" ->
        {:error, :blank_query}

      is_nil(operation) ->
        {:error, :invalid_external_operation}

      !is_binary(expression) or String.trim(expression) == "" ->
        {:error, :invalid_external_expression}

      true ->
        {:ok,
         %Problem{
           query: to_string(query),
           normalized_query: normalized_query,
           operation: operation,
           expression: prepare_expression(expression),
           variable: normalize_variable(variable),
           source: source
         }}
    end
  end

  def describe_problem(%Problem{} = problem) do
    operation = String.replace(problem.operation, "_", " ")
    variable_suffix = if problem.variable, do: " [#{problem.variable}]", else: ""
    "#{operation}: #{problem.expression}#{variable_suffix}"
  end

  defp build_problem(query, normalized_query, operation, expression, variable) do
    %Problem{
      query: to_string(query),
      normalized_query: normalized_query,
      operation: operation,
      expression: prepare_expression(expression),
      variable: normalize_variable(variable),
      source: :rule_based
    }
  end

  defp prepare_expression(nil), do: nil

  defp prepare_expression(expression) do
    expression
    |> String.trim()
    |> then(fn trimmed ->
      Enum.reduce(@expression_rewrites, trimmed, fn {pattern, replacement}, acc ->
        Regex.replace(pattern, acc, replacement)
      end)
    end)
    |> then(fn rewritten ->
      rewritten
      |> then(&Regex.replace(~r/(\d)\(/, &1, "\\1*("))
      |> then(&Regex.replace(~r/\)\(/, &1, ")*("))
      |> then(&Regex.replace(~r/\s+/, &1, " "))
    end)
    |> String.trim()
  end

  defp drop_leading_directive(query) do
    Regex.replace(~r/^(?:what is|calculate|compute|evaluate)\s+/i, query, "")
  end

  defp mathy_expression?(expression) do
    Regex.match?(~r/^[0-9a-zA-Z_+\-*\/^().=,\s]+$/, expression) and
      Regex.match?(~r/[\d+\-*\/^=()]/, expression) and
      expression_identifiers_valid?(expression)
  end

  defp expression_identifiers_valid?(expression) do
    expression
    |> then(&Regex.scan(~r/[A-Za-z_]\w*/, &1))
    |> List.flatten()
    |> Enum.all?(&valid_identifier?/1)
  end

  defp valid_identifier?(identifier) do
    normalized = String.downcase(identifier)

    normalized in @named_math_identifiers or
      Regex.match?(~r/^[a-z]\d*$/, normalized)
  end

  defp normalize_operation(operation) when is_atom(operation) do
    operation
    |> Atom.to_string()
    |> normalize_operation()
  end

  defp normalize_operation(operation) when is_binary(operation) do
    operation
    |> String.trim()
    |> String.downcase()
    |> case do
      operation when operation in @supported_operations -> operation
      _ -> nil
    end
  end

  defp normalize_operation(_operation), do: nil

  defp normalize_variable(variable) when is_binary(variable) do
    variable
    |> String.trim()
    |> case do
      "" -> nil
      cleaned -> cleaned
    end
  end

  defp normalize_variable(_variable), do: nil

  defp match_any(query, patterns) do
    Enum.find_value(patterns, &Regex.named_captures(&1, query))
  end
end
