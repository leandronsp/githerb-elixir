defmodule Githerb.SSH.IntegrationTest do
  @moduledoc """
  The real thing: a daemon on an ephemeral port, the real git binary, and a key
  that has to be registered for any of it to work.
  """

  use Githerb.DataCase, async: false

  import Githerb.AccountsFixtures

  alias Ecto.Adapters.SQL.Sandbox
  alias Githerb.Accounts
  alias Githerb.Repositories
  alias Githerb.SSH.Channel
  alias Githerb.SSH.Identity
  alias Githerb.SSH.KeyStore

  setup do
    # The connection and channel processes are started by :ssh, not by the test,
    # so they need the test's connection to see the fixtures.
    Sandbox.mode(Githerb.Repo, {:shared, self()})

    tmp = Path.join(System.tmp_dir!(), "ssh-int-#{System.unique_integer([:positive])}")
    system_dir = Path.join(tmp, "etc")
    root = Path.join(tmp, "repos")
    File.mkdir_p!(system_dir)
    File.mkdir_p!(root)

    Application.put_env(:githerb, :repos_root, root)

    {_out, 0} =
      System.cmd("ssh-keygen", [
        "-q",
        "-t",
        "ed25519",
        "-f",
        "#{system_dir}/ssh_host_ed25519_key",
        "-N",
        "",
        "-C",
        "host"
      ])

    {_out, 0} =
      System.cmd("ssh-keygen", [
        "-q",
        "-t",
        "ed25519",
        "-f",
        "#{tmp}/id",
        "-N",
        "",
        "-C",
        "tester"
      ])

    {:ok, daemon} =
      :ssh.daemon(0,
        system_dir: to_charlist(system_dir),
        key_cb: {KeyStore, []},
        key_cb_options: [system_dir: to_charlist(system_dir)],
        connectfun: &Identity.authenticated/3,
        ssh_cli: {Channel, []},
        auth_methods: ~c"publickey"
      )

    {:ok, info} = :ssh.daemon_info(daemon)
    port = Keyword.fetch!(info, :port)

    on_exit(fn ->
      :ssh.stop_daemon(daemon)
      _ = File.rm_rf(tmp)
      Application.delete_env(:githerb, :repos_root)
    end)

    scope = user_scope_fixture()
    {:ok, _} = Accounts.add_ssh_key(scope, %{body: File.read!("#{tmp}/id.pub")})
    {:ok, _} = Repositories.create_repository(scope, %{name: "site"})

    {:ok, tmp: tmp, port: port, scope: scope, root: root}
  end

  defp git(args, opts) do
    tmp = Keyword.fetch!(opts, :tmp)

    ssh =
      "ssh -i #{tmp}/id -o IdentitiesOnly=yes -o StrictHostKeyChecking=no " <>
        "-o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"

    System.cmd("git", args,
      cd: Keyword.get(opts, :cd, tmp),
      env: [{"GIT_SSH_COMMAND", ssh}, {"GIT_TERMINAL_PROMPT", "0"}],
      stderr_to_stdout: true
    )
  end

  defp remote(port, owner, name), do: "ssh://git@127.0.0.1:#{port}/#{owner}/#{name}.git"

  defp seed_work_tree(tmp) do
    work = Path.join(tmp, "work")
    File.mkdir_p!(work)
    File.write!(Path.join(work, "a.txt"), "hello\n")

    for args <- [
          ~w(init -q -b main),
          ~w(add a.txt),
          ~w(-c user.email=t@t -c user.name=t commit -qm first)
        ] do
      {_out, 0} = git(args, tmp: tmp, cd: work)
    end

    work
  end

  test "a push lands on disk, a clone brings it back, a pull catches up", context do
    %{tmp: tmp, port: port, scope: scope, root: root} = context
    work = seed_work_tree(tmp)
    url = remote(port, scope.user.login, "site")

    {out, status} = git(["push", url, "main"], tmp: tmp, cd: work)
    assert status == 0, out

    bare = Path.join([root, scope.user.login, "site.git"])
    assert File.exists?(Path.join(bare, "refs/heads/main"))

    {out, status} = git(["clone", "-q", url, "#{tmp}/clone"], tmp: tmp)
    assert status == 0, out
    assert File.read!("#{tmp}/clone/a.txt") == "hello\n"

    File.write!(Path.join(work, "b.txt"), "again\n")
    {_out, 0} = git(~w(add b.txt), tmp: tmp, cd: work)
    {_out, 0} = git(~w(-c user.email=t@t -c user.name=t commit -qm second), tmp: tmp, cd: work)
    {out, status} = git(["push", url, "main"], tmp: tmp, cd: work)
    assert status == 0, out

    {out, status} = git(~w(pull -q), tmp: tmp, cd: "#{tmp}/clone")
    assert status == 0, out
    assert File.exists?("#{tmp}/clone/b.txt")
  end

  test "a repository that does not exist is refused by name", context do
    %{tmp: tmp, port: port, scope: scope} = context
    work = seed_work_tree(tmp)

    {out, status} =
      git(["push", remote(port, scope.user.login, "missing"), "main"], tmp: tmp, cd: work)

    assert status != 0
    assert out =~ "no such repository"
  end

  test "someone else's private repository is refused as forbidden", context do
    %{tmp: tmp, port: port} = context
    stranger = user_scope_fixture()
    {:ok, _} = Repositories.create_repository(stranger, %{name: "theirs"})
    work = seed_work_tree(tmp)

    {out, status} =
      git(["push", remote(port, stranger.user.login, "theirs"), "main"], tmp: tmp, cd: work)

    assert status != 0
    assert out =~ "do not have access"
  end

  test "a public repository of theirs can be cloned but not pushed to", context do
    %{tmp: tmp, port: port} = context
    stranger = user_scope_fixture()
    {:ok, _} = Repositories.create_repository(stranger, %{name: "open", visibility: :public})
    url = remote(port, stranger.user.login, "open")

    {out, status} = git(["clone", "-q", url, "#{tmp}/open"], tmp: tmp)
    assert status == 0, out

    work = seed_work_tree(tmp)
    {out, status} = git(["push", url, "main"], tmp: tmp, cd: work)
    assert status != 0
    assert out =~ "do not have access"
  end

  test "an unregistered key never gets past authentication", context do
    %{tmp: tmp, port: port, scope: scope} = context

    {_out, 0} =
      System.cmd("ssh-keygen", [
        "-q",
        "-t",
        "ed25519",
        "-f",
        "#{tmp}/stranger",
        "-N",
        "",
        "-C",
        "nobody"
      ])

    ssh =
      "ssh -i #{tmp}/stranger -o IdentitiesOnly=yes -o StrictHostKeyChecking=no " <>
        "-o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"

    {out, status} =
      System.cmd("git", ["ls-remote", remote(port, scope.user.login, "site")],
        cd: tmp,
        env: [{"GIT_SSH_COMMAND", ssh}, {"GIT_TERMINAL_PROMPT", "0"}],
        stderr_to_stdout: true
      )

    assert status != 0
    assert out =~ "Permission denied"
  end
end
