# Receipts of the conditional card move a program (Dédalo) asks for. One row
# per applied move, keyed by the program's idempotency key inside the account:
# a retry with the same key and the same request answers this row and moves
# nothing again. Contract: docs/conditional-moves.md.
class CreateCardConditionalMoves < ActiveRecord::Migration[8.2]
  def change
    create_table :card_conditional_moves, id: :uuid do |t|
      t.uuid :account_id, null: false
      t.uuid :card_id, null: false
      t.uuid :moved_by_id
      t.string :key, null: false, limit: 64
      t.uuid :from_column_id
      t.uuid :to_column_id
      t.timestamps

      t.index [ :account_id, :key ], unique: true
      t.index :card_id
    end
  end
end
