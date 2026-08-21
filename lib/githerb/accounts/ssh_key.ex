defmodule Githerb.Accounts.SSHKey do
  @moduledoc """
  A public key a user registered, which is how a git connection is identified.

  The user pastes one field, the key itself. Everything else is derived from it
  by `Githerb.Accounts.PublicKey`, so the fingerprint we store is always the one
  that key really has.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Githerb.Accounts.PublicKey
  alias Githerb.Accounts.User

  @type t :: %__MODULE__{
          id: integer() | nil,
          title: String.t() | nil,
          algorithm: String.t() | nil,
          fingerprint: String.t() | nil,
          body: String.t() | nil,
          user_id: integer() | nil
        }

  schema "ssh_keys" do
    field :title, :string
    field :algorithm, :string
    field :fingerprint, :string
    field :body, :string

    belongs_to :user, User

    timestamps(type: :utc_datetime)
  end

  @messages %{
    blank: "can't be blank",
    invalid: "does not look like an SSH public key",
    private_key: "is a private key, paste the .pub one",
    unsupported_algorithm: "uses a key type we do not accept",
    multiple_keys: "holds more than one key, add them one at a time"
  }

  @doc "Derives the algorithm, fingerprint and canonical body from the pasted key."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(ssh_key, attrs) do
    ssh_key
    |> cast(attrs, [:title, :body])
    |> validate_required([:body])
    |> derive()
    |> validate_required([:title], message: "give this key a name")
    |> unique_constraint(:fingerprint, message: "is already registered")
    |> assoc_constraint(:user)
  end

  @spec derive(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  defp derive(%Ecto.Changeset{valid?: true} = changeset) do
    changeset |> get_field(:body) |> PublicKey.parse() |> apply_parsed(changeset)
  end

  defp derive(changeset), do: changeset

  @spec apply_parsed({:ok, PublicKey.t()} | {:error, PublicKey.reason()}, Ecto.Changeset.t()) ::
          Ecto.Changeset.t()
  defp apply_parsed({:ok, key}, changeset) do
    changeset
    |> put_change(:algorithm, key.algorithm)
    |> put_change(:fingerprint, key.fingerprint)
    |> put_change(:body, key.body)
    |> put_title(key.comment)
  end

  defp apply_parsed({:error, reason}, changeset),
    do: add_error(changeset, :body, Map.fetch!(@messages, reason))

  @spec put_title(Ecto.Changeset.t(), String.t() | nil) :: Ecto.Changeset.t()
  defp put_title(changeset, comment) do
    case {get_field(changeset, :title), comment} do
      {nil, comment} when is_binary(comment) -> put_change(changeset, :title, comment)
      _ -> changeset
    end
  end
end
