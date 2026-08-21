defmodule Githerb.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      GitherbWeb.Telemetry,
      Githerb.Repo,
      {DNSCluster, query: Application.get_env(:githerb, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Githerb.PubSub},
      {Registry, keys: :unique, name: Githerb.Git.LockRegistry},
      {Registry, keys: :unique, name: Githerb.SSH.IdentityRegistry},
      {DynamicSupervisor, name: Githerb.Git.LockSupervisor, strategy: :one_for_one},
      Githerb.SSH.Daemon,
      GitherbWeb.Endpoint
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: Githerb.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    GitherbWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
