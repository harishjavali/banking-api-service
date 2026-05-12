# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_05_12_203906) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "transactions", force: :cascade do |t|
    t.bigint "amount_cents", null: false
    t.string "amount_currency", limit: 3, default: "USD", null: false
    t.bigint "balance_after_cents", null: false
    t.datetime "created_at", null: false
    t.integer "kind", default: 0, null: false
    t.uuid "transfer_group_id"
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["transfer_group_id"], name: "index_transactions_on_transfer_group_id"
    t.index ["user_id", "created_at"], name: "index_transactions_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_transactions_on_user_id"
    t.check_constraint "amount_cents > 0", name: "transactions_amount_positive"
    t.check_constraint "balance_after_cents >= 0", name: "transactions_balance_after_non_negative"
    t.check_constraint "char_length(amount_currency::text) = 3", name: "transactions_amount_currency_iso4217_length"
  end

  create_table "users", force: :cascade do |t|
    t.bigint "balance_cents", default: 0, null: false
    t.string "balance_currency", limit: 3, default: "USD", null: false
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.string "pin_digest", null: false
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.check_constraint "balance_cents >= 0", name: "users_balance_non_negative"
    t.check_constraint "char_length(balance_currency::text) = 3", name: "users_balance_currency_iso4217_length"
  end

  add_foreign_key "transactions", "users"
end
