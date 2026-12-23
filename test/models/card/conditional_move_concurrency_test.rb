require "test_helper"

# Authoring answers: docs/test-audits/handy-3925.md.
class Card::ConditionalMoveConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  setup do
    Current.session = sessions(:david)
    @card = boards(:writebook).cards.create!(title: "Movimiento simultáneo", creator: users(:david), status: :published, column: columns(:writebook_triage))
    Current.reset
  end

  teardown do
    Current.reset
    @card&.destroy
  end

  test "of two simultaneous moves from the same origin only one applies" do
    origin = columns(:writebook_triage)
    destinations = [ columns(:writebook_in_progress), columns(:writebook_review) ]
    ready, release, outcomes = Queue.new, Queue.new, Queue.new

    threads = destinations.each_with_index.map do |destination, index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Current.user = users(:david)
          card = Card.find(@card.id)
          ready << true
          release.pop
          body = { "key" => "dedalo:race-#{index}", "from_column_id" => origin.id, "to_column_id" => destination.id }
          outcomes << Card::ConditionalMove::Request.perform(card: card, body: body, user: users(:david))
        rescue => error
          outcomes << error
        ensure
          Current.clear_all
        end
      end
    end
    2.times { ready.pop }
    2.times { release << true }
    threads.each(&:join)

    results = 2.times.map { outcomes.pop }
    assert_equal [ :conflict, :moved ], results.map { it.try(:status) || it }.sort_by(&:to_s)
    assert_equal :origin_mismatch, results.find { it.status == :conflict }.code

    moved = results.find(&:success?).receipt
    assert_equal moved.to_column_id, @card.reload.column_id
    assert_equal [ moved ], @card.conditional_moves.to_a
    assert_equal 1, @card.events.where(action: "card_triaged").count
  ensure
    threads&.each { |thread| thread.join(10) }
  end
end
