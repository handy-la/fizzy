require "test_helper"

# Handy #2957: entry notifications are each user's choice per column.
# Contract and RED evidence: docs/test-audits/handy-2957.md.
class Column::NotifiableTest < ActiveSupport::TestCase
  setup do
    @column = columns(:writebook_in_progress)
    boards(:writebook).accesses.update_all(involvement: "watching")
  end

  test "a column notifies every watcher until one of them mutes it" do
    assert @column.notifies_entry_to?(users(:kevin))
    assert_equal boards(:writebook).watchers.sort, @column.entry_watchers.sort
  end

  test "muting a column for one user leaves the other watchers notified" do
    @column.mute_entry_for(users(:kevin))

    assert_not @column.notifies_entry_to?(users(:kevin))
    assert @column.notifies_entry_to?(users(:jz))
    assert_not_includes @column.entry_watchers, users(:kevin)
    assert_includes @column.entry_watchers, users(:jz)
  end

  test "a mute covers only its own column" do
    @column.mute_entry_for(users(:kevin))

    assert columns(:writebook_on_hold).notifies_entry_to?(users(:kevin))
  end

  test "muting twice keeps one mute and notifying again removes it" do
    @column.mute_entry_for(users(:kevin))
    @column.mute_entry_for(users(:kevin))
    assert_equal 1, @column.mutes.where(user: users(:kevin)).count

    @column.notify_entry_to(users(:kevin))
    assert @column.notifies_entry_to?(users(:kevin))
  end
end
