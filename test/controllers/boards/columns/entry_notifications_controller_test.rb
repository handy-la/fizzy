require "test_helper"

# Handy #2957: each user sets which columns notify them, and only for themselves.
# Contract and RED evidence: docs/test-audits/handy-2957.md.
class Boards::Columns::EntryNotificationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as :kevin
    @column = columns(:writebook_in_progress)
  end

  test "update mutes the column for the current user only" do
    put board_column_entry_notification_path(@column.board, @column), params: { notify: "0" }

    assert_response :success
    assert_not @column.notifies_entry_to?(users(:kevin))
    assert @column.notifies_entry_to?(users(:jz))
    assert_select "turbo-frame##{dom_id(@column, :entry_notification)} input[type=checkbox]:not([checked])"
  end

  test "update notifies the current user again" do
    @column.mute_entry_for(users(:kevin))
    @column.mute_entry_for(users(:jz))

    put board_column_entry_notification_path(@column.board, @column), params: { notify: "1" }, as: :json

    assert_response :no_content
    assert @column.notifies_entry_to?(users(:kevin))
    assert_not @column.notifies_entry_to?(users(:jz))
  end

  test "update refuses a board the user cannot access" do
    logout_and_sign_in_as :david
    column = Column.create!(board: boards(:private), name: "Private", color: Column::Colored::DEFAULT_COLOR)

    put board_column_entry_notification_path(column.board, column), params: { notify: "0" }

    assert_response :not_found
    assert_empty column.mutes
  end
end
