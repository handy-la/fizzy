require "test_helper"

# Authoring answers: docs/test-audits/handy-4080.md.
class Card::PerformanceObservationFilterTest < ActiveSupport::TestCase
  setup do
    Current.session = sessions(:david)
    @pending_done = cards(:shipping)
    @satisfied_done = cards(:logo).tap { it.close(user: users(:david)) }
    @pending_open = cards(:layout)
    @plain_done = cards(:text).tap { it.close(user: users(:david)) }

    observe @pending_done, "pending", 1, key: "a" * 64
    observe @pending_done, "satisfied", 2, key: "b" * 64
    observe @satisfied_done, "satisfied", 2
    observe @pending_open, "pending", 1
  end

  test "the observation-pending index shows only closed cards with a pending observation" do
    filter = users(:david).filters.new indexed_by: "observation_pending"

    assert_predicate filter, :only_closed?
    assert_equal [ @pending_done ], filter.cards.to_a
    assert_includes users(:david).filters.new(indexed_by: "closed").cards, @plain_done
  end

  test "the index stays inside the filter owner's accessible cards" do
    boards(:writebook).update! all_access: false
    boards(:writebook).accesses.revoke_from users(:david)

    assert_empty users(:david).filters.new(indexed_by: "observation_pending").cards
  end

  test "the index is offered with the other status filters, as Done with an observation pending" do
    assert_includes Filter::INDEXES, "observation_pending"
    assert_equal "Done, observation pending", Filter.indexed_by_human_name("observation_pending")
  end

  private
    def observe(card, state, sequence, key: "c" * 64)
      card.performance_observations.create!(key: key, board: card.board, state: state, sequence: sequence,
        due_at: Time.utc(2027, 1, 1), body: { "key" => key, "state" => state, "sequence" => sequence }.to_json)
    end
end
