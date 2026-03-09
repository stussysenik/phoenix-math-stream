defmodule ElixirAi.Math.EngineTest do
  use ExUnit.Case, async: true

  alias ElixirAi.Math.Engine
  alias ElixirAi.Math.Providers.Sympy

  test "evaluates arithmetic queries with the native provider" do
    assert {:ok, result} = Engine.solve("2 plus 2 * 5")
    assert result.provider == "native"
    assert result.answer == "12"
    assert result.problem.operation == "evaluate"
  end

  test "returns a helpful parse error for non-math text" do
    assert {:error, %{message: message, steps: steps}} = Engine.solve("tell me a joke")
    assert message =~ "could not parse"
    assert Enum.any?(steps, &(&1.title == "Query failed"))
  end

  if Sympy.available?() do
    test "differentiates symbolic expressions with SymPy" do
      assert {:ok, result} = Engine.solve("differentiate x^3 + 2x")
      assert result.provider == "sympy"
      assert result.answer == "3*x**2 + 2"
      assert result.latex == "3 x^{2} + 2"
    end
  else
    @tag :skip
    test "differentiates symbolic expressions with SymPy" do
      :ok
    end
  end
end
