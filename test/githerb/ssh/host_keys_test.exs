defmodule Githerb.SSH.HostKeysTest do
  use ExUnit.Case, async: true

  alias Githerb.SSH.HostKeys

  @ed25519 "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIDrdYDzlbit81ByDx1wGDsQkC8hEBgK7x9PFUE4eCAk root@host"
  @fingerprint "SHA256:wWegGQNzVp5FM6Mk/OOHa2QBk+t+o/ti2X4XJYINNvQ"

  setup do
    dir = Path.join(System.tmp_dir!(), "hostkeys-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    {:ok, dir: dir}
  end

  test "reads a host key and labels the algorithm the way ssh-keygen does", %{dir: dir} do
    File.write!(Path.join(dir, "ssh_host_ed25519_key.pub"), @ed25519)

    assert [%{algorithm: "ED25519", fingerprint: @fingerprint}] = HostKeys.all(dir)
  end

  test "ignores private keys and anything else in the directory", %{dir: dir} do
    File.write!(Path.join(dir, "ssh_host_ed25519_key.pub"), @ed25519)
    File.write!(Path.join(dir, "ssh_host_ed25519_key"), "-----BEGIN OPENSSH PRIVATE KEY-----")
    File.write!(Path.join(dir, "authorized_keys"), @ed25519)

    assert length(HostKeys.all(dir)) == 1
  end

  test "a directory with no host keys is empty, not an error", %{dir: dir} do
    assert HostKeys.all(dir) == []
  end

  test "a corrupt host key is skipped rather than taking the page down", %{dir: dir} do
    File.write!(Path.join(dir, "ssh_host_rsa_key.pub"), "not a key at all")
    File.write!(Path.join(dir, "ssh_host_ed25519_key.pub"), @ed25519)

    assert [%{algorithm: "ED25519"}] = HostKeys.all(dir)
  end
end
