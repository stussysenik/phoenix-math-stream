defmodule ElixirAi.Math.Providers.Sympy do
  @moduledoc false

  alias ElixirAi.Math.Problem

  def status do
    case preflight() do
      {:ok, version} ->
        %{
          id: "sympy",
          name: "SymPy",
          available: true,
          detail: "Local symbolic engine ready (SymPy #{version})."
        }

      {:error, reason} ->
        %{
          id: "sympy",
          name: "SymPy",
          available: false,
          detail: reason
        }
    end
  end

  def available?, do: match?({:ok, _version}, preflight())

  def solve(%Problem{} = problem) do
    with {:ok, python} <- python_executable(),
         {:ok, script_path} <- script_path(),
         {:ok, payload} <- encode_payload(problem),
         {output, 0} <-
           System.cmd(python, [script_path, payload], stderr_to_stdout: true),
         {:ok, decoded} <- Jason.decode(output) do
      decode_response(decoded)
    else
      {:error, reason} ->
        {:skip, reason}

      {output, _status} ->
        {:error, extract_error(output)}

      error ->
        {:error, "SymPy call failed: #{inspect(error)}"}
    end
  end

  defp preflight do
    with {:ok, python} <- python_executable(),
         {version, 0} <-
           System.cmd(
             python,
             ["-c", "import sympy; print(sympy.__version__)"],
             stderr_to_stdout: true
           ) do
      {:ok, String.trim(version)}
    else
      {:error, reason} ->
        {:error, reason}

      {output, _status} ->
        {:error,
         "SymPy is unavailable. Run `mix math.setup` or install `requirements.txt`. #{extract_error(output)}"}
    end
  end

  defp python_executable do
    configured = Application.get_env(:elixir_ai, :math_backends, [])[:python_executable]
    project_python = Path.expand(".venv/bin/python", File.cwd!())

    cond do
      is_binary(configured) and configured != "" and File.exists?(configured) ->
        {:ok, configured}

      File.exists?(project_python) ->
        {:ok, project_python}

      python = System.find_executable("python3") ->
        {:ok, python}

      true ->
        {:error, "Python 3 was not found on PATH."}
    end
  end

  defp script_path do
    path = Path.join(File.cwd!(), "priv/python/math_solver.py")

    if File.exists?(path) do
      {:ok, path}
    else
      {:error, "SymPy solver script is missing from priv/python/math_solver.py."}
    end
  end

  defp encode_payload(problem) do
    Jason.encode(%{
      operation: problem.operation,
      expression: problem.expression,
      variable: problem.variable
    })
  end

  defp decode_response(%{"result" => result} = decoded) do
    {:ok,
     %{
       provider: "sympy",
       output: result,
       latex: decoded["latex"],
       details:
         decoded
         |> Map.take(["repr", "variable", "solutions"])
         |> Enum.reject(fn {_key, value} -> is_nil(value) or value == [] end)
         |> Map.new()
     }}
  end

  defp decode_response(%{"error" => message}) do
    {:error, message}
  end

  defp decode_response(_decoded) do
    {:error, "SymPy returned an unexpected response."}
  end

  defp extract_error(output) do
    trimmed = String.trim(output)

    case Jason.decode(trimmed) do
      {:ok, %{"error" => message}} -> message
      _ -> trimmed
    end
  end
end
