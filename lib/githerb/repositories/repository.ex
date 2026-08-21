defmodule Githerb.Repositories.Repository do
  @moduledoc """
  A repository belongs to exactly one account, and its name is only unique
  within that account, which is why the git URL carries the owner.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Githerb.Accounts.User

  @type visibility :: :private | :public

  @type t :: %__MODULE__{
          id: integer() | nil,
          name: String.t() | nil,
          description: String.t() | nil,
          visibility: visibility() | nil,
          user_id: integer() | nil
        }

  # Leading character is alphanumeric so a name can never be a dotfile or a
  # flag, and .git is refused because we append it ourselves.
  @name_format ~r/\A[a-z0-9][a-z0-9._-]*\z/

  schema "repositories" do
    field :name, :string
    field :description, :string
    field :visibility, Ecto.Enum, values: [:private, :public], default: :private

    belongs_to :user, User

    timestamps(type: :utc_datetime)
  end

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(repository, attrs) do
    repository
    |> cast(attrs, [:name, :description, :visibility])
    |> update_change(:name, &String.downcase/1)
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_format(:name, @name_format,
      message: "may start with a letter or digit, then letters, digits, dots, dashes"
    )
    |> validate_change(:name, &refuse_git_suffix/2)
    |> unique_constraint(:name,
      name: :repositories_user_id_name_index,
      message: "already exists on this account"
    )
    |> assoc_constraint(:user)
  end

  @spec refuse_git_suffix(atom(), String.t()) :: [{atom(), String.t()}]
  defp refuse_git_suffix(:name, name) do
    if String.ends_with?(name, ".git"), do: [name: "does not need the .git suffix"], else: []
  end
end
