require "test_helper"

# Authoring answers: docs/test-audits/handy-4080.md.
class Cards::PerformanceObservationsDisplayTest < ActionDispatch::IntegrationTest
  KEY = "d4" * 32

  setup do
    sign_in_as :david
    @done = cards(:shipping)
    @open = cards(:logo)
  end

  test "a done card shows the state and due date through the reused accessible indicator" do
    write @done, "pending", 1

    get cards_path(indexed_by: "observation_pending")
    assert_response :ok

    popover_id = "performance_observations_card_#{@done.id}"
    assert_select "#article_card_#{@done.id} .card__automatic-waits.card__performance-observations[data-controller=automatic-wait]" do
      assert_select "button.card__automatic-waits-button[aria-controls=?][aria-expanded=false]", popover_id do |buttons|
        assert_equal "Rendimiento: Observación pendiente, fecha prevista: 2027-01-01 00:00 UTC", buttons.sole["aria-label"]
      end
      assert_select "##{popover_id}[popover=auto]" do
        assert_select ".card__performance-observation[data-state=pending] .card__automatic-waits-reason", text: "Observación pendiente"
        assert_select "time[datetime=?]", "2027-01-01T00:00:00Z", text: "Fecha prevista: 2027-01-01 00:00 UTC"
      end
    end
  end

  test "writing the outcome touches the card, so its cached preview changes" do
    write @done, "pending", 1
    @done.reload

    assert_changes -> { @done.reload.updated_at } do
      travel 1.minute do
        write @done, "review_required", 2
      end
    end

    get cards_path(indexed_by: "closed")
    assert_select "#article_card_#{@done.id} .card__automatic-waits--required button[aria-label=?]",
      "Rendimiento: Observación: requiere revisión, fecha prevista: 2027-01-01 00:00 UTC"
    get cards_path(indexed_by: "observation_pending")
    assert_select "#article_card_#{@done.id}", count: 0
  end

  test "an open card does not show it" do
    write @open, "pending", 1

    get cards_path
    assert_select "#article_card_#{@open.id}"
    assert_select ".card__performance-observations", count: 0
  end

  private
    def write(card, state, sequence)
      body = { "schema" => 1, "key" => KEY, "board_id" => card.board_id, "attempt" => 1, "channel" => "web-g2",
        "due_at" => "2027-01-01T00:00:00Z", "state" => state, "sequence" => sequence }
      result = Card::PerformanceObservation::Write.perform(card: card, key: KEY, body: body, user: users(:david))
      assert_predicate result, :success?
    end
end
