module Transfers
  class Create
    Result = Struct.new(
      :success?, :sender, :recipient,
      :sender_transaction, :recipient_transaction,
      :transfer_group_id, :error, :status,
      keyword_init: true
    )

    class InsufficientBalance < StandardError; end

    GENERIC_RECIPIENT_ERROR = "Cannot transfer to that recipient".freeze

    def initialize(sender:, to_email:, amount_cents:)
      @sender       = sender
      @to_email     = to_email.to_s.downcase.strip
      @amount_cents = amount_cents
    end

    def call
      return failure("Amount must be a positive integer", :unprocessable_content) unless positive_amount?
      return failure(GENERIC_RECIPIENT_ERROR, :unprocessable_content) if @to_email.blank?

      recipient = User.find_by("LOWER(email) = ?", @to_email)
      # Single generic error covers both "no such user" and "self-transfer"
      # so an authenticated caller can't enumerate registered emails via this
      # endpoint, and can't tell whether the recipient they typed exists.
      return failure(GENERIC_RECIPIENT_ERROR, :unprocessable_content) if recipient.nil? || recipient.id == @sender.id

      unless recipient.balance_currency == @sender.balance_currency
        return failure(
          "Currency mismatch: account is #{@sender.balance_currency}, recipient is #{recipient.balance_currency}",
          :unprocessable_content
        )
      end

      transfer_group_id = SecureRandom.uuid
      sender_txn = recipient_txn = nil

      ApplicationRecord.transaction do
        # Deadlock avoidance: when A pays B at the same time as B pays A, both
        # threads must request locks in the same order. Sorting by id ensures
        # they queue behind each other rather than waiting on each other.
        sorted_ids       = [@sender.id, recipient.id].sort
        locked           = User.where(id: sorted_ids).order(:id).lock.index_by(&:id)
        sender_locked    = locked[@sender.id]
        recipient_locked = locked[recipient.id]

        raise InsufficientBalance if @amount_cents > sender_locked.balance_cents

        new_sender_balance    = sender_locked.balance_cents - @amount_cents
        new_recipient_balance = recipient_locked.balance_cents + @amount_cents

        sender_txn = sender_locked.transactions.create!(
          kind: :transfer_out,
          amount_cents: @amount_cents,
          amount_currency: sender_locked.balance_currency,
          balance_after_cents: new_sender_balance,
          transfer_group_id: transfer_group_id
        )
        recipient_txn = recipient_locked.transactions.create!(
          kind: :transfer_in,
          amount_cents: @amount_cents,
          amount_currency: recipient_locked.balance_currency,
          balance_after_cents: new_recipient_balance,
          transfer_group_id: transfer_group_id
        )

        sender_locked.update!(balance_cents: new_sender_balance)
        recipient_locked.update!(balance_cents: new_recipient_balance)

        # Keep refreshed instances so the caller's response carries the
        # post-transfer balances, not the stale pre-lock values.
        @sender    = sender_locked
        @recipient = recipient_locked
      end

      Result.new(
        success?: true,
        sender: @sender, recipient: @recipient,
        sender_transaction: sender_txn, recipient_transaction: recipient_txn,
        transfer_group_id: transfer_group_id,
        error: nil, status: :ok
      )
    rescue InsufficientBalance
      failure("Insufficient balance", :unprocessable_content)
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.error("Transfer failed sender=#{@sender&.id} to=#{@to_email}: #{e.class}: #{e.message}")
      failure("Internal server error", :internal_server_error)
    end

    private

    def positive_amount?
      @amount_cents.is_a?(Integer) && @amount_cents.positive?
    end

    def failure(message, status)
      Result.new(
        success?: false, sender: nil, recipient: nil,
        sender_transaction: nil, recipient_transaction: nil,
        transfer_group_id: nil, error: message, status: status
      )
    end
  end
end
