defmodule Githerb.Repo.Migrations.CreateSshKeys do
  use Ecto.Migration

  def change do
    create table(:ssh_keys) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :title, :string, null: false
      add :algorithm, :string, null: false
      add :fingerprint, :string, null: false
      add :body, :text, null: false

      timestamps(type: :utc_datetime)
    end

    # A key identifies one account. The same public key on two accounts would
    # make an authenticated connection ambiguous.
    create unique_index(:ssh_keys, [:fingerprint])
    create index(:ssh_keys, [:user_id])
  end
end
