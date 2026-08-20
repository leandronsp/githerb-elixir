defmodule App.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    Supervisor.start_link([App.SSHDaemon], strategy: :one_for_one, name: App.Supervisor)
  end
end
