defmodule App.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      {Registry, keys: :unique, name: App.RepoRegistry},
      {Registry, keys: :duplicate, name: App.EventRegistry},
      {DynamicSupervisor, name: App.RepoSupervisor, strategy: :one_for_one},
      App.SSHDaemon
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: App.Supervisor)
  end
end
