defmodule Githerb.Repo.Migrations.AddLoginToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :login, :citext, null: false
    end

    create unique_index(:users, [:login])
  end
end
