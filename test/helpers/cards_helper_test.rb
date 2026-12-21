require "test_helper"

class CardsHelperTest < ActionView::TestCase
  setup do
    Current.session = sessions(:david)
    @card = cards(:layout)
  end

  test "card_stage_name names the card's current stage" do
    @card.triage_into(columns(:writebook_review))
    assert_equal "Review", card_stage_name(@card.reload)

    @card.send_back_to_triage
    assert_equal "Maybe?", card_stage_name(@card.reload)

    @card.triage_into(columns(:writebook_review))
    @card.postpone
    assert_equal "Not now", card_stage_name(@card.reload)

    @card.triage_into(columns(:writebook_review))
    @card.close
    assert_predicate @card.reload.column, :present?, "a closed card keeps its column"
    assert_equal "Done", card_stage_name(@card)
  end
end
