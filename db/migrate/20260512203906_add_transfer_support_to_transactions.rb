class AddTransferSupportToTransactions < ActiveRecord::Migration[8.1]
  def change
    add_column :transactions, :transfer_group_id, :uuid

    # Two ledger rows (transfer_out + transfer_in) share the same UUID so we
    # can recover both legs of a transfer in O(log n) for audit / dispute flows.
    # Deposits and withdrawals leave this column NULL.
    add_index :transactions, :transfer_group_id
  end
end
