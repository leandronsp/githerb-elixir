defmodule Githerb.SSH.Daemon do
  @moduledoc """
  Owns the OTP SSH daemon. `:ssh.daemon/2` starts the listener inside the `:ssh`
  application's own supervision tree, so this process exists to tie its lifetime
  to ours: it holds the daemon ref and stops it on shutdown.
  """

  use GenServer

  alias Githerb.SSH.Endpoint
  alias Githerb.SSH.Identity
  alias Githerb.SSH.KeyStore

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(opts) do
    _ = Process.flag(:trap_exit, true)

    {:ok, ref} =
      :ssh.daemon(Keyword.get(opts, :port, Endpoint.port()),
        system_dir: ~c"priv/ssh",
        key_cb: {KeyStore, []},
        key_cb_options: [system_dir: ~c"priv/ssh"],
        connectfun: &Identity.authenticated/3,
        ssh_cli: {Githerb.SSH.Channel, []},
        auth_methods: ~c"publickey"
      )

    {:ok, ref}
  end

  @impl true
  def terminate(_reason, ref), do: :ssh.stop_daemon(ref)
end
