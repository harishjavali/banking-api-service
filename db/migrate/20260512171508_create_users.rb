class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string  :email,            null: false
      t.string  :pin_digest,       null: false
      t.bigint  :balance_cents,    null: false, default: 0
      t.string  :balance_currency, null: false, default: "USD", limit: 3

      t.timestamps
    end

    # Case-insensitive uniqueness: prevents Alice@example.com from being a
    # different user than alice@example.com. The model also downcases on save.
    add_index :users,
              "LOWER(email)",
              unique: true,
              name: "index_users_on_lower_email"

    # Defense-in-depth: even if a bug in app code tries to write a negative
    # balance, Postgres will refuse the row.
    add_check_constraint :users,
                         "balance_cents >= 0",
                         name: "users_balance_non_negative"

    # ISO 4217 currency codes are exactly 3 chars; reject anything else
    # at the DB layer.
    add_check_constraint :users,
                         "char_length(balance_currency) = 3",
                         name: "users_balance_currency_iso4217_length"
  end
end
