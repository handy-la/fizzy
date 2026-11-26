# Handy #2957: whether entering a column notifies is each user's choice, not the
# column's. A row mutes one column for one user; no row means the user is
# notified, as every column did by default.
#
# The global switch becomes the initial value of the personal one: everyone who
# had access to the board of a silenced column starts with that column muted.
# Down restores the switch on, as it was created: personal choices cannot be
# folded back into one value for everyone.
class CreateColumnMutes < ActiveRecord::Migration[8.2]
  class Column < ActiveRecord::Base
    self.table_name = "columns"
  end

  class Access < ActiveRecord::Base
    self.table_name = "accesses"
  end

  class Mute < ActiveRecord::Base
    self.table_name = "column_mutes"
  end

  def up
    create_table :column_mutes, id: :uuid do |t|
      t.uuid :account_id, null: false
      t.uuid :column_id, null: false
      t.uuid :user_id, null: false
      t.timestamps

      t.index :account_id
      t.index %i[ column_id user_id ], unique: true
      t.index :user_id
    end

    Mute.reset_column_information
    seed_mutes_from_silenced_columns

    remove_column :columns, :notify_on_entry
  end

  def down
    add_column :columns, :notify_on_entry, :boolean, default: true, null: false
    drop_table :column_mutes
  end

  private
    def seed_mutes_from_silenced_columns
      Column.where(notify_on_entry: false).find_each do |column|
        now = Time.current
        rows = Access.where(board_id: column.board_id).pluck(:user_id).map do |user_id|
          { id: ActiveRecord::Type::Uuid.generate, account_id: column.account_id, column_id: column.id, user_id: user_id, created_at: now, updated_at: now }
        end

        Mute.insert_all(rows) if rows.any?
      end
    end
end
