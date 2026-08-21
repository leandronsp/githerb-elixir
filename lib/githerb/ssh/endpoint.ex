defmodule Githerb.SSH.Endpoint do
  @moduledoc """
  Where this server answers git over SSH.

  The host comes from the web endpoint, because the two are the same machine
  and a user who reached the page over HTTPS should be told to push to the name
  they already typed.
  """

  @default_port 2222

  @spec host() :: String.t()
  def host do
    :githerb
    |> Application.get_env(GitherbWeb.Endpoint, [])
    |> Keyword.get(:url, [])
    |> Keyword.get(:host, "localhost")
  end

  @spec port() :: :inet.port_number()
  def port, do: Application.get_env(:githerb, :ssh_port, @default_port)
end
