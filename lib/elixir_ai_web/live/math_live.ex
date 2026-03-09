defmodule ElixirAiWeb.MathLive do
  use ElixirAiWeb, :live_view

  alias ElixirAi.Math.Engine

  @suggestions [
    "2 plus 2 * 5",
    "differentiate x^3 + 2x",
    "integrate sin(x)",
    "solve x^2 - 5x + 6 = 0 for x",
    "factor x^4 - 1"
  ]

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:page_title, "Core Backbone")
      |> assign(:running, false)
      |> assign(:result, nil)
      |> assign(:error_message, nil)
      |> assign(:run_id, nil)
      |> assign(:step_count, 0)
      |> assign(:provider_statuses, Engine.provider_statuses())
      |> assign(:suggestions, @suggestions)
      |> assign_form("differentiate x^3 + 2x")
      |> stream(:steps, [])

    {:ok, socket}
  end

  @impl true
  def handle_event("fill-example", %{"query" => query}, socket) do
    {:noreply, assign_form(socket, query)}
  end

  def handle_event("run", %{"math" => %{"query" => query}}, socket) do
    run_id = System.unique_integer([:positive])
    parent = self()

    Task.start(fn ->
      result =
        Engine.solve(query,
          notify: fn event ->
            send(parent, {:math_event, run_id, event})
          end
        )

      send(parent, {:math_complete, run_id, result})
    end)

    socket =
      socket
      |> assign(:running, true)
      |> assign(:result, nil)
      |> assign(:error_message, nil)
      |> assign(:run_id, run_id)
      |> assign(:step_count, 0)
      |> assign(:provider_statuses, Engine.provider_statuses())
      |> assign_form(query)
      |> stream(:steps, [], reset: true)

    {:noreply, socket}
  end

  @impl true
  def handle_info({:math_event, run_id, event}, %{assigns: %{run_id: run_id}} = socket) do
    socket =
      socket
      |> update(:step_count, &(&1 + 1))
      |> stream_insert(:steps, event)

    {:noreply, socket}
  end

  def handle_info({:math_complete, run_id, {:ok, result}}, %{assigns: %{run_id: run_id}} = socket) do
    socket =
      socket
      |> assign(:running, false)
      |> assign(:result, result)
      |> assign(:provider_statuses, Engine.provider_statuses())

    {:noreply, socket}
  end

  def handle_info(
        {:math_complete, run_id, {:error, %{message: message}}},
        %{assigns: %{run_id: run_id}} = socket
      ) do
    socket =
      socket
      |> assign(:running, false)
      |> assign(:error_message, message)
      |> assign(:provider_statuses, Engine.provider_statuses())

    {:noreply, socket}
  end

  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.flash_group flash={@flash} />
    <div class="math-shell min-h-screen text-base-content">
      <div class="mx-auto flex min-h-screen max-w-7xl flex-col gap-8 px-4 py-6 sm:px-6 lg:px-8 lg:py-8">
        <div class="grid gap-6 lg:grid-cols-[1.08fr_0.92fr]">
          <section class="math-panel math-panel-hero overflow-hidden p-6 sm:p-8">
            <div class="flex items-center justify-between gap-4">
              <div>
                <p class="math-kicker">Phoenix + SymPy + NVIDIA NIM</p>
                <h1 class="math-display mt-3 text-4xl leading-none sm:text-5xl">
                  Stream the math backbone before the AI frosting.
                </h1>
              </div>
              <Layouts.theme_toggle />
            </div>

            <p class="mt-5 max-w-2xl text-base leading-7 text-base-content/75 sm:text-lg">
              Natural-language queries flow through a deterministic parser first, then a local
              symbolic engine, with NVIDIA NIM and Wolfram ready as fallbacks when configured.
            </p>

            <div class="mt-8 grid gap-3 md:grid-cols-2">
              <div
                :for={provider <- @provider_statuses}
                class="rounded-[1.4rem] border border-base-300/70 bg-base-100/75 p-4 shadow-sm"
              >
                <div class="flex items-center justify-between gap-3">
                  <p class="text-sm font-semibold uppercase tracking-[0.24em] text-base-content/55">
                    {provider.name}
                  </p>
                  <span class={provider_badge_class(provider.available)}>
                    {if provider.available, do: "ready", else: "waiting"}
                  </span>
                </div>
                <p class="mt-3 text-sm leading-6 text-base-content/70">{provider.detail}</p>
              </div>
            </div>

            <div class="mt-8">
              <div class="flex items-center justify-between gap-4">
                <p class="text-sm font-semibold uppercase tracking-[0.24em] text-base-content/55">
                  Good starter prompts
                </p>
                <span class="text-xs text-base-content/50">Click to load into the composer.</span>
              </div>
              <div class="mt-3 flex flex-wrap gap-2">
                <button
                  :for={query <- @suggestions}
                  type="button"
                  phx-click="fill-example"
                  phx-value-query={query}
                  class="rounded-full border border-base-300 bg-base-100/85 px-4 py-2 text-sm transition hover:-translate-y-0.5 hover:border-primary/50 hover:bg-primary/10"
                >
                  {query}
                </button>
              </div>
            </div>
          </section>

          <section class="math-panel p-5 sm:p-6">
            <div class="flex items-center justify-between gap-4">
              <div>
                <p class="text-sm font-semibold uppercase tracking-[0.24em] text-base-content/55">
                  Query Console
                </p>
                <h2 class="math-display mt-2 text-3xl leading-none">Run the pipeline</h2>
              </div>
              <span class={[
                "rounded-full px-3 py-1 text-xs font-semibold uppercase tracking-[0.24em]",
                @running && "bg-warning/18 text-warning",
                !@running && "bg-success/15 text-success"
              ]}>
                {if @running, do: "streaming", else: "idle"}
              </span>
            </div>

            <.form for={@form} id="math-form" phx-submit="run" class="mt-5 space-y-4">
              <.input
                field={@form[:query]}
                type="textarea"
                rows="4"
                label="Math query"
                placeholder="Ask for arithmetic, algebra, derivatives, integrals, factoring, or solving."
                class="w-full rounded-[1.2rem] border border-base-300 bg-base-100/90 px-4 py-3 text-base leading-7 shadow-sm focus:border-primary/60 focus:outline-none"
                error_class="border-error"
              />
              <div class="flex flex-wrap items-center gap-3">
                <.button class="btn btn-primary rounded-full px-5" disabled={@running}>
                  {if @running, do: "Processing…", else: "Run query"}
                </.button>
                <span class="text-sm text-base-content/60">
                  Native math is always on. SymPy powers symbolic work. NIM and Wolfram are optional.
                </span>
              </div>
            </.form>

            <div class="mt-6 grid gap-4 xl:grid-cols-[1.02fr_0.98fr]">
              <div class="rounded-[1.4rem] border border-base-300/80 bg-base-100/85 p-4 shadow-sm sm:p-5">
                <div class="flex items-center justify-between gap-4">
                  <p class="text-sm font-semibold uppercase tracking-[0.24em] text-base-content/55">
                    Result
                  </p>
                  <span
                    :if={@result}
                    class="rounded-full bg-primary/12 px-3 py-1 text-xs font-semibold uppercase tracking-[0.24em] text-primary"
                  >
                    {@result.provider}
                  </span>
                </div>

                <div :if={@result} class="mt-4 space-y-4">
                  <div>
                    <p class="text-xs uppercase tracking-[0.24em] text-base-content/45">Answer</p>
                    <p class="mt-2 rounded-[1rem] bg-neutral/90 px-4 py-4 font-mono text-lg leading-8 text-neutral-content">
                      {@result.answer}
                    </p>
                  </div>

                  <div>
                    <p class="text-xs uppercase tracking-[0.24em] text-base-content/45">Problem</p>
                    <p class="mt-2 text-sm leading-7 text-base-content/75">
                      {Map.fetch!(@result.problem, :operation)} → {Map.fetch!(
                        @result.problem,
                        :expression
                      )}
                      <span :if={Map.get(@result.problem, :variable)}>
                        [variable: {Map.get(@result.problem, :variable)}]
                      </span>
                    </p>
                  </div>

                  <div :if={@result.latex}>
                    <p class="text-xs uppercase tracking-[0.24em] text-base-content/45">LaTeX</p>
                    <p class="mt-2 rounded-[1rem] border border-base-300 bg-base-100 px-4 py-3 font-mono text-sm leading-7 text-base-content/75">
                      {@result.latex}
                    </p>
                  </div>
                </div>

                <div
                  :if={@error_message}
                  class="mt-4 rounded-[1rem] border border-error/30 bg-error/10 px-4 py-4 text-sm leading-7 text-error"
                >
                  {@error_message}
                </div>

                <div
                  :if={!@result && !@error_message}
                  class="mt-4 rounded-[1rem] border border-dashed border-base-300 bg-base-200/40 px-4 py-8 text-sm leading-7 text-base-content/60"
                >
                  Submit a query to see the selected backend, the normalized problem, and the final answer.
                </div>
              </div>

              <div class="rounded-[1.4rem] border border-base-300/80 bg-base-100/85 p-4 shadow-sm sm:p-5">
                <div class="flex items-center justify-between gap-4">
                  <p class="text-sm font-semibold uppercase tracking-[0.24em] text-base-content/55">
                    Execution Stream
                  </p>
                  <span class="text-xs text-base-content/45">{@step_count} events</span>
                </div>

                <div id="math-steps" phx-update="stream" class="mt-4 space-y-3">
                  <div
                    :for={{dom_id, step} <- @streams.steps}
                    id={dom_id}
                    class="rounded-[1.15rem] border border-base-300/70 bg-base-100/95 p-4 transition"
                  >
                    <div class="flex items-center justify-between gap-3">
                      <p class="text-sm font-semibold text-base-content">{step.title}</p>
                      <span class={step_badge_class(step.status)}>{step.status}</span>
                    </div>
                    <p class="mt-2 text-sm leading-6 text-base-content/70">{step.detail}</p>
                    <p class="mt-3 text-[0.68rem] uppercase tracking-[0.24em] text-base-content/35">
                      {step.stage} · {step.inserted_at}
                    </p>
                  </div>
                </div>

                <div
                  :if={@step_count == 0}
                  class="mt-4 rounded-[1rem] border border-dashed border-base-300 bg-base-200/40 px-4 py-8 text-sm leading-7 text-base-content/60"
                >
                  Provider attempts and parsing steps will stream here as the query executes.
                </div>
              </div>
            </div>
          </section>
        </div>
      </div>
    </div>
    """
  end

  defp assign_form(socket, query) do
    assign(socket, :form, to_form(%{"query" => query}, as: "math"))
  end

  defp provider_badge_class(true),
    do:
      "rounded-full bg-success/15 px-3 py-1 text-xs font-semibold uppercase tracking-[0.24em] text-success"

  defp provider_badge_class(false),
    do:
      "rounded-full bg-base-200 px-3 py-1 text-xs font-semibold uppercase tracking-[0.24em] text-base-content/55"

  defp step_badge_class("success"),
    do:
      "rounded-full bg-success/15 px-3 py-1 text-xs font-semibold uppercase tracking-[0.24em] text-success"

  defp step_badge_class("warning"),
    do:
      "rounded-full bg-warning/15 px-3 py-1 text-xs font-semibold uppercase tracking-[0.24em] text-warning"

  defp step_badge_class("error"),
    do:
      "rounded-full bg-error/15 px-3 py-1 text-xs font-semibold uppercase tracking-[0.24em] text-error"

  defp step_badge_class(_status),
    do:
      "rounded-full bg-info/15 px-3 py-1 text-xs font-semibold uppercase tracking-[0.24em] text-info"
end
