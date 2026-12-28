# Performance observations an external producer (Dédalo) records on a card
# after it closes: one row per obligation key, holding exactly the object the
# producer wrote. Contract: docs/performance-observations.md.
class CreateCardPerformanceObservations < ActiveRecord::Migration[8.2]
  def change
    create_table :card_performance_observations, id: :uuid do |t|
      t.uuid :account_id, null: false
      t.uuid :card_id, null: false
      t.uuid :board_id, null: false
      t.uuid :written_by_id
      t.string :key, null: false, limit: 64
      t.string :state, null: false, limit: 32
      t.integer :sequence, null: false
      t.datetime :due_at, null: false
      t.text :body, null: false
      t.timestamps

      t.index [ :card_id, :key ], unique: true
      t.index [ :state, :card_id ]
      t.index :account_id
    end
  end
end
