defmodule ElixirAi.Math.Providers.Native do
  @moduledoc false

  alias ElixirAi.Math.Problem

  @operators ["+", "-", "*", "/", "^", :neg]

  def status do
    %{
      id: "native",
      name: "Native",
      available: true,
      detail: "Pure arithmetic in Elixir for instant fallback."
    }
  end

  def solve(%Problem{operation: "evaluate", expression: expression}) do
    if arithmetic_only?(expression) do
      case evaluate(expression) do
        {:ok, value} ->
          {:ok,
           %{
             provider: "native",
             output: format_number(value),
             latex: nil,
             details: %{exact_value: value}
           }}

        {:error, reason} ->
          {:error, reason}
      end
    else
      {:skip, "Native arithmetic only supports numeric expressions."}
    end
  end

  def solve(%Problem{}), do: {:skip, "Native arithmetic is only used for direct evaluation."}

  defp evaluate(expression) do
    with {:ok, tokens} <- tokenize(expression),
         {:ok, rpn} <- to_rpn(tokens),
         {:ok, value} <- eval_rpn(rpn) do
      {:ok, value}
    end
  end

  defp arithmetic_only?(expression) do
    Regex.match?(~r/^[0-9+\-*\/^().\s]+$/, expression)
  end

  defp tokenize(expression) do
    compact = String.replace(expression, ~r/\s+/, "")
    tokens = Regex.scan(~r/\d+(?:\.\d+)?|[()+\-*\/^]/, compact) |> List.flatten()

    if Enum.join(tokens) == compact do
      {:ok, tokens}
    else
      {:error, "Unsupported token found in numeric expression."}
    end
  end

  defp to_rpn(tokens) do
    tokens
    |> Enum.reduce_while({:ok, {[], [], nil}}, fn token, {:ok, {output, operators, previous}} ->
      cond do
        number?(token) ->
          {:cont, {:ok, {[parse_number(token) | output], operators, :number}}}

        token == "(" ->
          {:cont, {:ok, {output, ["(" | operators], "("}}}

        token == ")" ->
          case pop_until_open_paren(output, operators) do
            {:ok, {next_output, next_operators}} ->
              {:cont, {:ok, {next_output, next_operators, ")"}}}

            {:error, reason} ->
              {:halt, {:error, reason}}
          end

        operator?(token) ->
          normalized = normalize_operator(token, previous)
          {next_output, next_operators} = unwind_operators(output, operators, normalized)
          {:cont, {:ok, {next_output, [normalized | next_operators], normalized}}}

        true ->
          {:halt, {:error, "Could not parse arithmetic expression."}}
      end
    end)
    |> case do
      {:ok, {output, operators, _previous}} ->
        finalize_rpn(output, operators)

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp eval_rpn(rpn) do
    Enum.reduce_while(rpn, {:ok, []}, fn token, {:ok, stack} ->
      cond do
        is_number(token) ->
          {:cont, {:ok, [token | stack]}}

        token == :neg ->
          case stack do
            [value | rest] -> {:cont, {:ok, [-value | rest]}}
            _ -> {:halt, {:error, "Malformed unary operator in expression."}}
          end

        token in ["+", "-", "*", "/", "^"] ->
          case stack do
            [right, left | rest] ->
              case apply_operator(token, left, right) do
                {:ok, result} -> {:cont, {:ok, [result | rest]}}
                {:error, reason} -> {:halt, {:error, reason}}
              end

            _ ->
              {:halt, {:error, "Malformed arithmetic expression."}}
          end

        true ->
          {:halt, {:error, "Unexpected token during evaluation."}}
      end
    end)
    |> case do
      {:ok, [value]} -> {:ok, value}
      {:ok, _stack} -> {:error, "Malformed arithmetic expression."}
      {:error, reason} -> {:error, reason}
    end
  end

  defp apply_operator("+", left, right), do: {:ok, left + right}
  defp apply_operator("-", left, right), do: {:ok, left - right}
  defp apply_operator("*", left, right), do: {:ok, left * right}
  defp apply_operator("^", left, right), do: {:ok, :math.pow(left, right)}

  defp apply_operator("/", _left, right) when abs(right) < 1.0e-12,
    do: {:error, "Division by zero is not allowed."}

  defp apply_operator("/", left, right), do: {:ok, left / right}

  defp finalize_rpn(output, []), do: {:ok, Enum.reverse(output)}

  defp finalize_rpn(output, [operator | operators]) do
    if operator == "(" do
      {:error, "Mismatched parentheses in arithmetic expression."}
    else
      finalize_rpn([operator | output], operators)
    end
  end

  defp pop_until_open_paren(_output, []),
    do: {:error, "Mismatched parentheses in arithmetic expression."}

  defp pop_until_open_paren(output, ["(" | operators]), do: {:ok, {output, operators}}

  defp pop_until_open_paren(output, [operator | operators]) do
    pop_until_open_paren([operator | output], operators)
  end

  defp unwind_operators(output, [top | rest], incoming) do
    if top in @operators and should_pop?(incoming, top) do
      unwind_operators([top | output], rest, incoming)
    else
      {output, [top | rest]}
    end
  end

  defp unwind_operators(output, operators, _incoming), do: {output, operators}

  defp normalize_operator("-", nil), do: :neg
  defp normalize_operator("-", "("), do: :neg
  defp normalize_operator("-", previous) when previous in @operators, do: :neg
  defp normalize_operator(token, _previous), do: token

  defp should_pop?(incoming, existing) do
    (left_assoc?(incoming) and precedence(incoming) <= precedence(existing)) or
      (right_assoc?(incoming) and precedence(incoming) < precedence(existing))
  end

  defp precedence(:neg), do: 4
  defp precedence("^"), do: 3
  defp precedence("*"), do: 2
  defp precedence("/"), do: 2
  defp precedence("+"), do: 1
  defp precedence("-"), do: 1

  defp left_assoc?(operator), do: operator in ["+", "-", "*", "/"]
  defp right_assoc?(operator), do: operator in ["^", :neg]

  defp operator?(token), do: token in ["+", "-", "*", "/", "^"]
  defp number?(token), do: Regex.match?(~r/^\d+(?:\.\d+)?$/, token)

  defp parse_number(token) do
    if String.contains?(token, ".") do
      String.to_float(token)
    else
      token
      |> String.to_integer()
      |> Kernel.*(1.0)
    end
  end

  defp format_number(value) when is_float(value) do
    rounded = Float.round(value, 12)

    if rounded == trunc(rounded) do
      rounded
      |> trunc()
      |> Integer.to_string()
    else
      rounded
      |> :erlang.float_to_binary(decimals: 12)
      |> String.trim_trailing("0")
      |> String.trim_trailing(".")
    end
  end
end
