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

ActiveRecord::Schema[8.2].define(version: 2026_12_29_060000) do
  create_table "accesses", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "accessed_at"
    t.uuid "account_id", null: false
    t.uuid "board_id", null: false
    t.datetime "created_at", null: false
    t.string "involvement", default: "access_only", null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["account_id", "accessed_at"], name: "index_accesses_on_account_id_and_accessed_at"
    t.index ["board_id", "user_id"], name: "index_accesses_on_board_id_and_user_id", unique: true
    t.index ["board_id"], name: "index_accesses_on_board_id"
    t.index ["user_id"], name: "index_accesses_on_user_id"
  end

  create_table "account_cancellations", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.uuid "initiated_by_id", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_cancellations_on_account_id", unique: true
  end

  create_table "account_external_id_sequences", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "value", default: 0, null: false
    t.index ["value"], name: "index_account_external_id_sequences_on_value", unique: true
  end

  create_table "account_import_admissions", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "identity_id", null: false
    t.uuid "account_id"
    t.uuid "import_id"
    t.bigint "reserved_bytes", default: 0, null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_import_admissions_on_account_id"
    t.index ["identity_id", "created_at"], name: "index_account_import_admissions_on_identity_id_and_created_at"
    t.index ["import_id"], name: "index_account_import_admissions_on_import_id", unique: true
  end

  create_table "account_imports", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.string "failure_reason"
    t.uuid "identity_id", null: false
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_imports_on_account_id"
    t.index ["identity_id"], name: "index_account_imports_on_identity_id"
  end

  create_table "account_join_codes", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "usage_count", default: 0, null: false
    t.bigint "usage_limit", default: 10, null: false
    t.index ["account_id", "code"], name: "index_account_join_codes_on_account_id_and_code", unique: true
  end

  create_table "account_signup_locks", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "value", default: 0, null: false
  end

  create_table "accounts", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "cards_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.bigint "external_account_id"
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["external_account_id"], name: "index_accounts_on_external_account_id", unique: true
  end

  create_table "action_pack_passkey_consumed_challenges", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "digest", null: false
    t.datetime "expires_at"
    t.index ["digest"], name: "index_action_pack_passkey_consumed_challenges_on_digest", unique: true
    t.index ["expires_at"], name: "index_action_pack_passkey_consumed_challenges_on_expires_at"
  end

  create_table "action_pack_passkeys", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "aaguid"
    t.boolean "backed_up"
    t.datetime "created_at", null: false
    t.string "credential_id", null: false
    t.uuid "holder_id", null: false
    t.string "holder_type", null: false
    t.string "name"
    t.binary "public_key", null: false
    t.bigint "sign_count", default: 0, null: false
    t.text "transports"
    t.datetime "updated_at", null: false
    t.index ["credential_id"], name: "index_action_pack_passkeys_on_credential_id", unique: true
    t.index ["holder_type", "holder_id"], name: "index_action_pack_passkeys_on_holder_type_and_holder_id"
  end

  create_table "action_text_rich_texts", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.text "body", size: :long
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.uuid "record_id", null: false
    t.string "record_type", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_action_text_rich_texts_on_account_id"
    t.index ["record_type", "record_id", "name"], name: "index_action_text_rich_texts_uniqueness", unique: true
  end

  create_table "active_storage_attachments", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.uuid "record_id", null: false
    t.string "record_type", null: false
    t.index ["account_id"], name: "index_active_storage_attachments_on_account_id"
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["account_id"], name: "index_active_storage_blobs_on_account_id"
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
    t.check_constraint "byte_size >= 0", name: "active_storage_blobs_nonnegative_byte_size"
  end

  create_table "active_storage_variant_records", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["account_id"], name: "index_active_storage_variant_records_on_account_id"
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "assignees_filters", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "assignee_id", null: false
    t.uuid "filter_id", null: false
    t.index ["assignee_id"], name: "index_assignees_filters_on_assignee_id"
    t.index ["filter_id"], name: "index_assignees_filters_on_filter_id"
  end

  create_table "assigners_filters", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "assigner_id", null: false
    t.uuid "filter_id", null: false
    t.index ["assigner_id"], name: "index_assigners_filters_on_assigner_id"
    t.index ["filter_id"], name: "index_assigners_filters_on_filter_id"
  end

  create_table "assignments", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "assignee_id", null: false
    t.uuid "assigner_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_assignments_on_account_id"
    t.index ["assignee_id", "card_id"], name: "index_assignments_on_assignee_id_and_card_id", unique: true
    t.index ["card_id"], name: "index_assignments_on_card_id"
  end

  create_table "board_publications", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "board_id", null: false
    t.datetime "created_at", null: false
    t.string "key"
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_board_publications_on_account_id"
    t.index ["board_id"], name: "index_board_publications_on_board_id"
    t.index ["key"], name: "index_board_publications_on_key", unique: true
  end

  create_table "boards", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.boolean "all_access", default: false, null: false
    t.datetime "created_at", null: false
    t.uuid "creator_id", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_boards_on_account_id"
    t.index ["creator_id"], name: "index_boards_on_creator_id"
  end

  create_table "boards_filters", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "board_id", null: false
    t.uuid "filter_id", null: false
    t.index ["board_id"], name: "index_boards_filters_on_board_id"
    t.index ["filter_id"], name: "index_boards_filters_on_filter_id"
  end

  create_table "card_activity_spikes", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_card_activity_spikes_on_account_id"
    t.index ["card_id"], name: "index_card_activity_spikes_on_card_id", unique: true
  end

  create_table "card_automatic_wait_fences", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.bigint "epoch", default: 0, null: false
    t.string "reason", limit: 32
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_card_automatic_wait_fences_on_account_id"
    t.index ["card_id"], name: "index_card_automatic_wait_fences_on_card_id", unique: true
  end

  create_table "card_automatic_waits", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.uuid "declared_by_id"
    t.bigint "epoch", null: false
    t.string "expected_event", limit: 200, null: false
    t.string "human_condition", limit: 16, null: false
    t.string "key", limit: 64, null: false
    t.datetime "next_check_at"
    t.string "owner", limit: 100, null: false
    t.string "producer", limit: 16, null: false
    t.string "reason", limit: 200, null: false
    t.string "request_digest", limit: 64, null: false
    t.datetime "retired_at"
    t.string "retired_reason", limit: 32
    t.bigint "revision", default: 1, null: false
    t.string "run_id", limit: 100, null: false
    t.bigint "run_sequence", null: false
    t.string "state", limit: 16, null: false
    t.datetime "updated_at", null: false
    t.datetime "valid_until", null: false
    t.index ["account_id"], name: "index_card_automatic_waits_on_account_id"
    t.index ["card_id", "key"], name: "index_card_automatic_waits_on_card_id_and_key", unique: true
    t.index ["card_id", "retired_at"], name: "index_card_automatic_waits_on_card_id_and_retired_at"
  end

  create_table "card_conditional_creations", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id"
    t.datetime "created_at", null: false
    t.uuid "creator_id", null: false
    t.string "key", limit: 64, null: false
    t.string "request_digest", limit: 64, null: false
    t.datetime "updated_at", null: false
    t.index ["board_id"], name: "index_card_conditional_creations_on_board_id"
    t.index ["creator_id", "key"], name: "index_card_conditional_creations_on_creator_id_and_key", unique: true
  end

  create_table "card_conditional_moves", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.uuid "from_column_id"
    t.string "key", limit: 64, null: false
    t.uuid "moved_by_id"
    t.uuid "to_column_id"
    t.datetime "updated_at", null: false
    t.index ["account_id", "key"], name: "index_card_conditional_moves_on_account_id_and_key", unique: true
    t.index ["card_id"], name: "index_card_conditional_moves_on_card_id"
  end

  create_table "card_goldnesses", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_card_goldnesses_on_account_id"
    t.index ["card_id"], name: "index_card_goldnesses_on_card_id", unique: true
  end

  create_table "card_not_nows", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id"
    t.index ["account_id"], name: "index_card_not_nows_on_account_id"
    t.index ["card_id"], name: "index_card_not_nows_on_card_id", unique: true
    t.index ["user_id"], name: "index_card_not_nows_on_user_id"
  end

  create_table "card_performance_observations", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "board_id", null: false
    t.text "body", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.datetime "due_at", null: false
    t.string "key", limit: 64, null: false
    t.integer "sequence", null: false
    t.string "state", limit: 32, null: false
    t.datetime "updated_at", null: false
    t.uuid "written_by_id"
    t.index ["account_id"], name: "index_card_performance_observations_on_account_id"
    t.index ["card_id", "key"], name: "index_card_performance_observations_on_card_id_and_key", unique: true
    t.index ["state", "card_id"], name: "index_card_performance_observations_on_state_and_card_id"
  end

  create_table "card_suggestion_admissions", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "created_at"], name: "index_card_suggestion_admissions_on_account_id_and_created_at"
    t.index ["created_at"], name: "index_card_suggestion_admissions_on_created_at"
  end

  create_table "card_suggestion_queues", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "value", default: 0, null: false
    t.uuid "last_account_id"
  end

  create_table "card_suggestion_requests", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "card_id", null: false
    t.uuid "user_id", null: false
    t.string "kind", limit: 255, null: false
    t.string "token", limit: 255, null: false
    t.string "fingerprint", limit: 255, null: false
    t.string "status", limit: 255, default: "pending", null: false
    t.text "description", limit: 16777215
    t.text "suggestion", limit: 65535
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "requested_at"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.string "error_category"
    t.index ["status", "expires_at"], name: "index_card_suggestion_requests_on_status_and_expires_at"
    t.index ["user_id", "status", "expires_at"], name: "idx_on_user_id_status_expires_at_4f8f7611e0"
    t.index ["card_id", "user_id", "kind"], name: "index_card_suggestion_requests_on_card_id_and_user_id_and_kind", unique: true
  end

  create_table "cards", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "board_id", null: false
    t.uuid "column_id"
    t.datetime "created_at", null: false
    t.uuid "creator_id", null: false
    t.date "due_on"
    t.datetime "last_active_at", null: false
    t.bigint "number", null: false
    t.string "status", default: "drafted", null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.index ["account_id", "board_id", "status"], name: "index_cards_on_account_id_and_board_id_and_status"
    t.index ["account_id", "last_active_at", "status"], name: "index_cards_on_account_id_and_last_active_at_and_status"
    t.index ["account_id", "number"], name: "index_cards_on_account_id_and_number", unique: true
    t.index ["board_id"], name: "index_cards_on_board_id"
    t.index ["column_id"], name: "index_cards_on_column_id"
  end

  create_table "closers_filters", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "closer_id", null: false
    t.uuid "filter_id", null: false
    t.index ["closer_id"], name: "index_closers_filters_on_closer_id"
    t.index ["filter_id"], name: "index_closers_filters_on_filter_id"
  end

  create_table "closures", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id"
    t.index ["account_id"], name: "index_closures_on_account_id"
    t.index ["card_id", "created_at"], name: "index_closures_on_card_id_and_created_at"
    t.index ["card_id"], name: "index_closures_on_card_id", unique: true
    t.index ["user_id"], name: "index_closures_on_user_id"
  end

  create_table "column_mutes", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "column_id", null: false
    t.uuid "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_column_mutes_on_account_id"
    t.index ["column_id", "user_id"], name: "index_column_mutes_on_column_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_column_mutes_on_user_id"
  end

  create_table "columns", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "board_id", null: false
    t.string "color", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_columns_on_account_id"
    t.index ["board_id", "position"], name: "index_columns_on_board_id_and_position"
    t.index ["board_id"], name: "index_columns_on_board_id"
  end

  create_table "comments", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.string "client_token", limit: 64
    t.datetime "created_at", null: false
    t.uuid "creator_id", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_comments_on_account_id"
    t.index ["card_id", "creator_id", "client_token"], name: "index_comments_on_card_id_and_creator_id_and_client_token", unique: true
    t.index ["card_id"], name: "index_comments_on_card_id"
  end

  create_table "creators_filters", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "creator_id", null: false
    t.uuid "filter_id", null: false
    t.index ["creator_id"], name: "index_creators_filters_on_creator_id"
    t.index ["filter_id"], name: "index_creators_filters_on_filter_id"
  end

  create_table "entropies", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.bigint "auto_postpone_period", default: 2592000, null: false
    t.uuid "container_id", null: false
    t.string "container_type", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_entropies_on_account_id"
    t.index ["container_type", "container_id", "auto_postpone_period"], name: "idx_on_container_type_container_id_auto_postpone_pe_3d79b50517"
    t.index ["container_type", "container_id"], name: "index_entropy_configurations_on_container", unique: true
  end

  create_table "events", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "action", null: false
    t.uuid "board_id", null: false
    t.datetime "created_at", null: false
    t.uuid "creator_id", null: false
    t.uuid "eventable_id", null: false
    t.string "eventable_type", null: false
    t.json "particulars", default: -> { "(json_object())" }
    t.datetime "updated_at", null: false
    t.index ["account_id", "action"], name: "index_events_on_account_id_and_action"
    t.index ["board_id", "action", "created_at"], name: "index_events_on_board_id_and_action_and_created_at"
    t.index ["board_id"], name: "index_events_on_board_id"
    t.index ["creator_id"], name: "index_events_on_creator_id"
    t.index ["eventable_type", "eventable_id"], name: "index_events_on_eventable"
  end

  create_table "exports", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.string "status", default: "pending", null: false
    t.string "type"
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["account_id"], name: "index_exports_on_account_id"
    t.index ["type"], name: "index_exports_on_type"
    t.index ["user_id"], name: "index_exports_on_user_id"
  end

  create_table "filters", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.uuid "creator_id", null: false
    t.json "fields", default: -> { "(json_object())" }, null: false
    t.string "params_digest", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_filters_on_account_id"
    t.index ["creator_id", "params_digest"], name: "index_filters_on_creator_id_and_params_digest", unique: true
  end

  create_table "filters_tags", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "filter_id", null: false
    t.uuid "tag_id", null: false
    t.index ["filter_id"], name: "index_filters_tags_on_filter_id"
    t.index ["tag_id"], name: "index_filters_tags_on_tag_id"
  end

  create_table "identities", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email_address", null: false
    t.boolean "staff", default: false, null: false
    t.datetime "updated_at", null: false
    t.index ["email_address"], name: "index_identities_on_email_address", unique: true
  end

  create_table "identity_access_tokens", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id"
    t.string "audience"
    t.string "authorization_code_jti"
    t.datetime "created_at", null: false
    t.uuid "delegated_from_id"
    t.text "description"
    t.datetime "expires_at"
    t.uuid "identity_id", null: false
    t.uuid "oauth_client_id"
    t.string "permission"
    t.string "refresh_token"
    t.string "refresh_token_digest", limit: 80
    t.string "token"
    t.string "token_digest", limit: 80
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_identity_access_tokens_on_account_id"
    t.index ["authorization_code_jti"], name: "index_identity_access_tokens_on_authorization_code_jti", unique: true
    t.index ["delegated_from_id"], name: "index_identity_access_tokens_on_delegated_from_id"
    t.index ["identity_id"], name: "index_access_token_on_identity_id"
    t.index ["oauth_client_id"], name: "index_identity_access_tokens_on_oauth_client_id"
    t.index ["refresh_token"], name: "index_identity_access_tokens_on_refresh_token", unique: true
    t.index ["refresh_token_digest"], name: "index_identity_access_tokens_on_refresh_token_digest", unique: true
    t.index ["token_digest"], name: "index_identity_access_tokens_on_token_digest", unique: true
  end

  create_table "identity_transfers", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.uuid "identity_id", null: false
    t.string "token", null: false
    t.datetime "updated_at", null: false
    t.index ["identity_id"], name: "index_identity_transfers_on_identity_id"
    t.index ["token"], name: "index_identity_transfers_on_token", unique: true
  end

  create_table "magic_links", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.uuid "identity_id"
    t.integer "purpose", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_magic_links_on_code", unique: true
    t.index ["expires_at"], name: "index_magic_links_on_expires_at"
    t.index ["identity_id"], name: "index_magic_links_on_identity_id"
  end

  create_table "mentions", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.uuid "mentionee_id", null: false
    t.uuid "mentioner_id", null: false
    t.uuid "source_id", null: false
    t.string "source_type", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_mentions_on_account_id"
    t.index ["mentionee_id"], name: "index_mentions_on_mentionee_id"
    t.index ["mentioner_id"], name: "index_mentions_on_mentioner_id"
    t.index ["source_type", "source_id"], name: "index_mentions_on_source"
  end

  create_table "notification_bundles", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "ends_at", null: false
    t.datetime "starts_at", null: false
    t.integer "status", default: 0, null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["account_id"], name: "index_notification_bundles_on_account_id"
    t.index ["ends_at", "status"], name: "index_notification_bundles_on_ends_at_and_status"
    t.index ["user_id", "starts_at", "ends_at"], name: "idx_on_user_id_starts_at_ends_at_7eae5d3ac5"
    t.index ["user_id", "status"], name: "index_notification_bundles_on_user_id_and_status"
  end

  create_table "notifications", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.uuid "creator_id"
    t.datetime "read_at"
    t.uuid "source_id", null: false
    t.string "source_type", null: false
    t.integer "unread_count", default: 0, null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["account_id"], name: "index_notifications_on_account_id"
    t.index ["creator_id"], name: "index_notifications_on_creator_id"
    t.index ["source_type", "source_id"], name: "index_notifications_on_source"
    t.index ["user_id", "card_id"], name: "index_notifications_on_user_id_and_card_id", unique: true
    t.index ["user_id", "read_at", "updated_at"], name: "index_notifications_on_user_id_and_read_at_and_updated_at", order: { read_at: :desc, updated_at: :desc }
    t.index ["user_id"], name: "index_notifications_on_user_id"
  end

  create_table "oauth_clients", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "client_id", null: false
    t.boolean "client_id_metadata_document", default: false
    t.string "client_secret_digest", limit: 80
    t.datetime "created_at", null: false
    t.boolean "dynamically_registered", default: false
    t.string "metadata_etag", limit: 191
    t.datetime "metadata_expires_at"
    t.datetime "metadata_fetched_at"
    t.string "name", null: false
    t.string "protected_resource"
    t.json "redirect_uris"
    t.json "scopes"
    t.string "token_endpoint_auth_method", default: "none", null: false
    t.boolean "trusted", default: false
    t.datetime "updated_at", null: false
    t.index ["client_id"], name: "index_oauth_clients_on_client_id", unique: true
  end

  create_table "oauth_redeemed_authorization_codes", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "jti", limit: 36, null: false
    t.index ["created_at"], name: "index_oauth_redeemed_authorization_codes_on_created_at"
    t.index ["jti"], name: "index_oauth_redeemed_authorization_codes_on_jti", unique: true
  end

  create_table "oauth_retired_refresh_tokens", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "access_token_id", null: false
    t.datetime "created_at", null: false
    t.string "refresh_token_digest", limit: 80, null: false
    t.text "successor_payload"
    t.string "successor_refresh_token_digest", limit: 80, null: false
    t.index ["access_token_id"], name: "index_oauth_retired_refresh_tokens_on_access_token_id"
    t.index ["created_at"], name: "index_oauth_retired_refresh_tokens_on_created_at"
    t.index ["refresh_token_digest"], name: "index_oauth_retired_refresh_tokens_on_refresh_token_digest", unique: true
  end

  create_table "pins", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["account_id"], name: "index_pins_on_account_id"
    t.index ["card_id", "user_id"], name: "index_pins_on_card_id_and_user_id", unique: true
    t.index ["card_id"], name: "index_pins_on_card_id"
    t.index ["user_id"], name: "index_pins_on_user_id"
  end

  create_table "push_subscriptions", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "auth_key"
    t.datetime "created_at", null: false
    t.text "endpoint"
    t.string "endpoint_digest", limit: 64, null: false
    t.uuid "oauth_client_id"
    t.string "p256dh_key"
    t.uuid "session_id"
    t.datetime "updated_at", null: false
    t.string "user_agent", limit: 4096
    t.uuid "user_id", null: false
    t.string "client_id", limit: 64
    t.index ["account_id"], name: "index_push_subscriptions_on_account_id"
    t.index ["endpoint_digest"], name: "index_push_subscriptions_on_endpoint_digest", unique: true
    t.index ["oauth_client_id"], name: "index_push_subscriptions_on_oauth_client_id"
    t.index ["session_id"], name: "index_push_subscriptions_on_session_id"
    t.index ["user_id", "endpoint"], name: "index_push_subscriptions_on_user_id_and_endpoint", unique: true, length: { endpoint: 255 }
  end

  create_table "reactions", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "content", limit: 16, null: false
    t.datetime "created_at", null: false
    t.uuid "reactable_id", null: false
    t.string "reactable_type", null: false
    t.uuid "reacter_id", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_reactions_on_account_id"
    t.index ["reactable_type", "reactable_id"], name: "index_reactions_on_reactable_type_and_reactable_id"
    t.index ["reacter_id"], name: "index_reactions_on_reacter_id"
  end

  create_table "search_queries", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.string "terms", limit: 2000, null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["account_id"], name: "index_search_queries_on_account_id"
    t.index ["user_id", "terms"], name: "index_search_queries_on_user_id_and_terms", length: { terms: 255 }
    t.index ["user_id", "updated_at"], name: "index_search_queries_on_user_id_and_updated_at", unique: true
    t.index ["user_id"], name: "index_search_queries_on_user_id"
  end

  create_table "search_records_0", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_0_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_0_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_0_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_1", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_1_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_1_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_1_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_10", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_10_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_10_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_10_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_11", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_11_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_11_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_11_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_12", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_12_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_12_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_12_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_13", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_13_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_13_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_13_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_14", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_14_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_14_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_14_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_15", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_15_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_15_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_15_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_2", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_2_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_2_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_2_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_3", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_3_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_3_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_3_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_4", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_4_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_4_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_4_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_5", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_5_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_5_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_5_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_6", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_6_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_6_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_6_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_7", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_7_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_7_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_7_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_8", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_8_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_8_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_8_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "search_records_9", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.string "account_key", default: "", null: false
    t.uuid "board_id", null: false
    t.uuid "card_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.uuid "searchable_id", null: false
    t.string "searchable_type", null: false
    t.string "title"
    t.index ["account_id"], name: "index_search_records_9_on_account_id"
    t.index ["account_key", "content", "title"], name: "index_search_records_9_on_account_key_and_content_and_title", type: :fulltext
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_9_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "sessions", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.uuid "identity_id", null: false
    t.string "ip_address"
    t.datetime "updated_at", null: false
    t.string "user_agent", limit: 4096
    t.index ["identity_id"], name: "index_sessions_on_identity_id"
  end

  create_table "steps", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.boolean "completed", default: false, null: false
    t.text "content", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_steps_on_account_id"
    t.index ["card_id", "completed"], name: "index_steps_on_card_id_and_completed"
    t.index ["card_id"], name: "index_steps_on_card_id"
  end

  create_table "storage_entries", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "blob_id"
    t.uuid "board_id"
    t.datetime "created_at", null: false
    t.bigint "delta", null: false
    t.string "operation", null: false
    t.uuid "recordable_id"
    t.string "recordable_type"
    t.string "request_id"
    t.uuid "user_id"
    t.index ["account_id"], name: "index_storage_entries_on_account_id"
    t.index ["blob_id"], name: "index_storage_entries_on_blob_id"
    t.index ["board_id"], name: "index_storage_entries_on_board_id"
    t.index ["recordable_type", "recordable_id"], name: "index_storage_entries_on_recordable"
    t.index ["request_id"], name: "index_storage_entries_on_request_id"
    t.index ["user_id"], name: "index_storage_entries_on_user_id"
  end

  create_table "storage_representation_slots", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.integer "position", null: false
    t.index ["account_id", "position"], name: "index_storage_representation_slots_on_account_id_and_position", unique: true
  end

  create_table "storage_totals", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "bytes_stored", default: 0, null: false
    t.datetime "created_at", null: false
    t.uuid "last_entry_id"
    t.uuid "owner_id", null: false
    t.string "owner_type", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id"], name: "index_storage_totals_on_owner_type_and_owner_id", unique: true
  end

  create_table "storage_upload_reservations", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "identity_id", null: false
    t.uuid "blob_id", null: false
    t.bigint "byte_size", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_storage_upload_reservations_on_account_id"
    t.index ["blob_id"], name: "index_storage_upload_reservations_on_blob_id", unique: true
    t.index ["expires_at"], name: "index_storage_upload_reservations_on_expires_at"
    t.index ["identity_id"], name: "index_storage_upload_reservations_on_identity_id"
  end

  create_table "taggings", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.uuid "tag_id", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_taggings_on_account_id"
    t.index ["card_id", "tag_id"], name: "index_taggings_on_card_id_and_tag_id", unique: true
    t.index ["tag_id"], name: "index_taggings_on_tag_id"
  end

  create_table "tags", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.index ["account_id", "title"], name: "index_tags_on_account_id_and_title", unique: true
  end

  create_table "tick_healths", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "board_id", null: false
    t.string "product_id", limit: 100, null: false
    t.string "stage_id", limit: 100, null: false
    t.bigint "revision", default: 0, null: false
    t.string "request_digest", limit: 64, null: false
    t.text "evidence", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_tick_healths_on_account_id"
    t.index ["board_id", "stage_id"], name: "index_tick_healths_on_board_id_and_stage_id", unique: true
  end

  create_table "user_settings", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.integer "bundle_email_frequency", default: 0, null: false
    t.datetime "created_at", null: false
    t.string "timezone_name"
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.index ["account_id"], name: "index_user_settings_on_account_id"
    t.index ["user_id", "bundle_email_frequency"], name: "index_user_settings_on_user_id_and_bundle_email_frequency"
    t.index ["user_id"], name: "index_user_settings_on_user_id"
  end

  create_table "users", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.uuid "identity_id"
    t.string "name", null: false
    t.string "role", default: "member", null: false
    t.datetime "updated_at", null: false
    t.datetime "verified_at"
    t.index ["account_id", "identity_id"], name: "index_users_on_account_id_and_identity_id", unique: true
    t.index ["account_id", "role"], name: "index_users_on_account_id_and_role"
    t.index ["identity_id"], name: "index_users_on_identity_id"
  end

  create_table "watches", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.uuid "card_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "user_id", null: false
    t.boolean "watching", default: true, null: false
    t.index ["account_id"], name: "index_watches_on_account_id"
    t.index ["card_id"], name: "index_watches_on_card_id"
    t.index ["user_id", "card_id"], name: "index_watches_on_user_id_and_card_id"
    t.index ["user_id"], name: "index_watches_on_user_id"
  end

  create_table "webhook_creations", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "created_at"], name: "index_webhook_creations_on_account_id_and_created_at"
    t.index ["created_at"], name: "index_webhook_creations_on_created_at"
  end

  create_table "webhook_delinquency_trackers", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.integer "consecutive_failures_count", default: 0
    t.datetime "created_at", null: false
    t.datetime "first_failure_at"
    t.datetime "updated_at", null: false
    t.uuid "webhook_id", null: false
    t.index ["account_id"], name: "index_webhook_delinquency_trackers_on_account_id"
    t.index ["webhook_id"], name: "index_webhook_delinquency_trackers_on_webhook_id"
  end

  create_table "webhook_deliveries", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.uuid "event_id", null: false
    t.text "request", size: :long
    t.text "response"
    t.string "state", null: false
    t.datetime "updated_at", null: false
    t.uuid "webhook_id", null: false
    t.index ["account_id", "state", "created_at"], name: "idx_on_account_id_state_created_at_c55e4ab539"
    t.index ["account_id"], name: "index_webhook_deliveries_on_account_id"
    t.index ["created_at"], name: "index_webhook_deliveries_on_created_at"
    t.index ["event_id"], name: "index_webhook_deliveries_on_event_id"
    t.index ["webhook_id"], name: "index_webhook_deliveries_on_webhook_id"
  end

  create_table "webhook_dispatches", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "value", default: 0, null: false
    t.uuid "last_account_id"
    t.string "token", limit: 255
    t.datetime "leased_until"
    t.boolean "running", default: false, null: false
  end

  create_table "webhook_retries", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "created_at"], name: "index_webhook_retries_on_account_id_and_created_at"
    t.index ["created_at"], name: "index_webhook_retries_on_created_at"
  end

  create_table "webhooks", id: :uuid, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.uuid "account_id", null: false
    t.boolean "active", default: true, null: false
    t.uuid "board_id", null: false
    t.datetime "created_at", null: false
    t.uuid "created_via_id"
    t.uuid "creator_id"
    t.string "name"
    t.string "signing_secret", null: false
    t.text "subscribed_actions"
    t.datetime "updated_at", null: false
    t.text "url", null: false
    t.index ["account_id"], name: "index_webhooks_on_account_id"
    t.index ["board_id", "subscribed_actions"], name: "index_webhooks_on_board_id_and_subscribed_actions", length: { subscribed_actions: 255 }
    t.index ["created_via_id"], name: "index_webhooks_on_created_via_id"
    t.index ["creator_id"], name: "index_webhooks_on_creator_id"
  end
end
