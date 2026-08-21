defmodule App.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      AppWeb.Telemetry,
      App.Repo,
      {DNSCluster, query: Application.get_env(:app, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: App.PubSub},
      {Registry, keys: :unique, name: App.LockRegistry},
      {DynamicSupervisor, name: App.LockSupervisor, strategy: :one_for_one},
      App.SSHDaemon,
      AppWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: App.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    AppWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
