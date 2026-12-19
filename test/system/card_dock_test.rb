require "application_system_test_case"

# Handy: the card dock follows the scroll once the card's header leaves the
# screen, even while the rest of a long card is still in view.
class CardDockSystemTest < ApplicationSystemTestCase
  setup do
    sign_in_as(users(:david))
    @card = cards(:layout)
    @card.update!(description: Array.new(80) { |line| "Line #{line} of a long description." }.join("\n\n"))
  end

  test "the dock appears when the header scrolls off and hides when it comes back" do
    visit_card_at_top
    assert_no_selector ".card-dock--visible"

    page.execute_script(<<~JS)
      const header = document.querySelector(".card__header").getBoundingClientRect()
      window.scrollBy(0, header.bottom + 20)
    JS

    assert_selector ".card-dock--visible", wait: 5
    assert page.evaluate_script(%(document.querySelector(".card-perma__bg").getBoundingClientRect().bottom > 0)),
      "the card body should still be on screen"

    page.execute_script("window.scrollTo(0, 0)")
    assert_no_selector ".card-dock--visible", wait: 5
  end

  test "Done from the dock turns its button into the done state and keeps the dock in view" do
    visit_card_at_top
    page.execute_script(%(window.scrollBy(0, document.querySelector(".card__header").getBoundingClientRect().bottom + 20)))
    assert_selector ".card-dock--visible", wait: 5

    within(".card-dock") { click_on "Mark as Done" }

    assert_selector ".card-dock--visible .card-dock__button--closed", wait: 5
    assert @card.reload.closed?
  end

  # Handy #3711: a card opens on its last message, so the jump at the far right
  # goes back to the top of the page. Audit: docs/test-audits/handy-3711.md.
  test "the dock goes to the top of the page and back to the board" do
    visit card_url(@card)
    assert_selector ".card__header"
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    assert_selector ".card-dock--visible", wait: 5

    within(".card-dock") { click_on "Go to the top" }
    Timeout.timeout(5) do
      sleep 0.1 until page.evaluate_script("window.scrollY") == 0
    end
    assert_no_selector ".card-dock--visible", wait: 5

    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    assert_selector ".card-dock--visible", wait: 5
    within(".card-dock") { click_on "Back to #{@card.board.name}" }
    assert_current_path board_path(@card.board)
  end

  private
    # A card opens on its latest message (Handy #1265); these cases scroll from the top.
    def visit_card_at_top
      visit card_url(@card)
      assert_selector ".card__header"
      page.execute_script("window.scrollTo(0, 0)")
    end
end
