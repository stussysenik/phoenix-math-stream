defmodule ElixirAi.Math.Problem do
  @moduledoc false

  @enforce_keys [:query, :normalized_query, :operation, :expression, :source]
  defstruct [:query, :normalized_query, :operation, :expression, :variable, :source]

  def to_map(%__MODULE__{} = problem) do
    problem
    |> Map.from_struct()
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Map.new()
  end
end
