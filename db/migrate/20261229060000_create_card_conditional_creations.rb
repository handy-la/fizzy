# Receipts of the conditional card creation a program asks for. One row per
# decided request, applied (card_id) or rejected as stale (no card_id), keyed by
# the program's key inside its user. Contract: docs/conditional-cards.md.
class CreateCardConditionalCreations < ActiveRecord::Migration[8.2]
  def change
    create_table :card_conditional_creations, id: :uuid do |t|
      t.uuid :account_id, null: false
      t.uuid :board_id, null: false
      t.uuid :creator_id, null: false
      t.uuid :card_id
      t.string :key, null: false, limit: 64
      t.string :request_digest, null: false, limit: 64
      t.timestamps

      t.index [ :creator_id, :key ], unique: true
      t.index :board_id
    end
  end
end
