defmodule ElixirAi.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      ElixirAiWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:elixir_ai, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: ElixirAi.PubSub},
      # Start a worker by calling: ElixirAi.Worker.start_link(arg)
      # {ElixirAi.Worker, arg},
      # Start to serve requests, typically the last entry
      ElixirAiWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: ElixirAi.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    ElixirAiWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
