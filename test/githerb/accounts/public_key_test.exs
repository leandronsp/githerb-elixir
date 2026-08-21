defmodule Githerb.Accounts.PublicKeyTest do
  use ExUnit.Case, async: true

  alias Githerb.Accounts.PublicKey

  @ed25519 "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIDrdYDzlbit81ByDx1wGDsQkC8hEBgK7x9PFUE4eCAk alice@laptop"
  @ed25519_fingerprint "SHA256:wWegGQNzVp5FM6Mk/OOHa2QBk+t+o/ti2X4XJYINNvQ"

  @rsa "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQC8mFgEDh8ZcEY4jZBP7lDncF+NQmAwehu6LctxII/GAWM3G6k/HbhIX8F99r0krkbQxaNIn1EMWOsHC3ObXlMLesh/c+8ptMiz5wcHMES/eQyndE98AeUetojtQcaXPI04i6SALioLjACJimDMwxdNktYnu10JrFAICcAoKntLhOiYqDo/m9AqQqvegX9EwE3DjmD244LdwsN94prrR1u19yNpA7OHTqXbCmgZDh9Lgc6U35MyEcm0EXhtpmu2q9D7iuKhi8S1+pNEZedqVzlSDQytfrbu9SLB1fQC5TvS9f8o7kmDYXd7VTyU4GdokvhRolKi0no4QZQfJr/HB2Qf"
  @rsa_fingerprint "SHA256:+VRv6fEQm1GuG2aqfDXjFCbnu0dZaPobYIDDeNeS7vI"

  @ecdsa "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBG902MbLUHeh8wYg1IX76tnLQuyPYwXJcLVMuX0YKWNgsg8dci/YMmjc2mXf9bosYxq0FCCHdtAx+X7hZll5K+M= bob@desktop"

  describe "keys we accept" do
    test "ed25519, with the fingerprint ssh-keygen reports" do
      assert {:ok, key} = PublicKey.parse(@ed25519)
      assert key.algorithm == "ssh-ed25519"
      assert key.fingerprint == @ed25519_fingerprint
      assert key.comment == "alice@laptop"
    end

    test "rsa" do
      assert {:ok, key} = PublicKey.parse(@rsa)
      assert key.algorithm == "ssh-rsa"
      assert key.fingerprint == @rsa_fingerprint
    end

    test "ecdsa" do
      assert {:ok, key} = PublicKey.parse(@ecdsa)
      assert key.algorithm == "ecdsa-sha2-nistp256"
      assert key.comment == "bob@desktop"
    end

    test "a key with no comment" do
      assert {:ok, key} = PublicKey.parse(@rsa)
      assert key.comment == nil
    end

    test "a comment with spaces in it stays whole" do
      assert {:ok, key} = PublicKey.parse(@ed25519 <> " on the old machine")
      assert key.comment == "alice@laptop on the old machine"
    end

    test "surrounding whitespace and a trailing newline" do
      assert {:ok, key} = PublicKey.parse("  \n" <> @ed25519 <> "\n\n")
      assert key.fingerprint == @ed25519_fingerprint
    end

    test "the stored body drops the comment, so the same key is one key" do
      assert {:ok, with_comment} = PublicKey.parse(@ed25519)
      assert {:ok, without} = PublicKey.parse(@ed25519 <> " somewhere else")
      assert with_comment.body == without.body
      refute String.contains?(with_comment.body, "alice@laptop")
    end
  end

  describe "keys we refuse" do
    test "nothing at all" do
      assert {:error, :blank} = PublicKey.parse("")
      assert {:error, :blank} = PublicKey.parse("   \n  ")
    end

    test "not a key" do
      assert {:error, :invalid} = PublicKey.parse("hello there")
      assert {:error, :invalid} = PublicKey.parse("ssh-ed25519 not-base64-at-all")
    end

    test "a private key pasted by mistake says so, instead of blaming the line count" do
      private = """
      -----BEGIN OPENSSH PRIVATE KEY-----
      b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAABAAAAMwAAAAtzc2gtZW
      -----END OPENSSH PRIVATE KEY-----
      """

      assert {:error, :private_key} = PublicKey.parse(private)
    end

    test "an algorithm we do not accept" do
      assert {:error, :unsupported_algorithm} =
               PublicKey.parse("ssh-dss AAAAB3NzaC1kc3MAAACBAP1234 old@key")
    end

    test "more than one key at once" do
      assert {:error, :multiple_keys} = PublicKey.parse(@ed25519 <> "\n" <> @ecdsa)
    end
  end
end
