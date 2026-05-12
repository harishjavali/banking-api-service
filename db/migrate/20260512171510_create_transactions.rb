class CreateTransactions < ActiveRecord::Migration[8.1]
  def change
    create_table :transactions do |t|
      t.references :user, null: false, foreign_key: true

      t.bigint  :amount_cents,        null: false
      t.bigint  :balance_after_cents, null: false
      t.string  :amount_currency,     null: false, default: "USD", limit: 3

      # enum kind: { deposit: 0 } in the model. Integer-backed enums keep
      # rows small and let us add :withdrawal, :transfer later without a
      # data migration.
      t.integer :kind, null: false, default: 0

      t.timestamps
    end

    # Deposits are positive by definition. This guard is independent of any
    # future kind we add; if we introduce withdrawals later we will store
    # those as separate rows with their own sign convention or kind+sign.
    add_check_constraint :transactions,
                         "amount_cents > 0",
                         name: "transactions_amount_positive"

    add_check_constraint :transactions,
                         "balance_after_cents >= 0",
                         name: "transactions_balance_after_non_negative"

    add_check_constraint :transactions,
                         "char_length(amount_currency) = 3",
                         name: "transactions_amount_currency_iso4217_length"

    # Most reads will fetch a user's recent transactions ordered by time.
    add_index :transactions, [:user_id, :created_at]
  end
end
