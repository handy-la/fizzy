require "test_helper"

# Real transactions on several connections, in both orders of the write lock.
# Authoring answers: docs/test-audits/fizzy-custom-4099.md.
class Card::ConditionalCreationConcurrencyTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  setup do
    @user = users(:david)
    Current.account = accounts("37s")
    Current.session = sessions(:david)
    @board = Board.create!(name: "Admisión simultánea", creator: @user)
    @reference = @board.cards.create!(title: "Referencia", status: "published")
    @comment = @reference.comments.create!(body: "Ejemplo del lector")
  end

  teardown do
    @threads&.each { it.join(10) }
    Current.account = accounts("37s")
    Current.session = sessions(:david)
    @board.destroy!
    Current.reset
  end

  test "of two simultaneous creations on the same evidence only one applies" do
    evidence = revision
    outcomes = simultaneously(*2.times.map { |index| -> { create_card(evidence, key: "race:#{index}") } })

    assert_equal %i[ created stale ], outcomes.map { it.try(:status) || it }.sort_by(&:to_s)
    assert_equal 2, @board.cards.count
    assert_equal 1, @board.conditional_creations.where.not(card_id: nil).count
  end

  test "simultaneous copies of one request create one card and all answer it" do
    evidence = revision
    outcomes = simultaneously(*4.times.map { -> { create_card(evidence, key: "same") } })

    assert_equal %i[ created replayed replayed replayed ], outcomes.map { it.try(:status) || it }.sort_by(&:to_s)
    assert_equal 1, outcomes.map { it.card.id }.uniq.size
    assert_equal 2, @board.cards.count
    assert_equal 1, @board.conditional_creations.count
  end

  test "a write in progress when the creation arrives is waited for and makes it stale" do
    {
      "an edited comment" => -> { Comment.find(@comment.id).update!(body: "También implementa la fuente") },
      "another card" => -> { Board.find(@board.id).cards.create!(title: "Implementa la fuente", status: "published") },
      "a closed card" => -> { Card.find(@reference.id).close },
      "a deleted comment" => -> { Comment.find(@comment.id).destroy! }
    }.each_with_index do |(name, write), index|
      evidence = revision
      written, commit = Queue.new, Queue.new

      writer = in_thread do
        ApplicationRecord.transaction do
          write.call
          written << true
          commit.pop
        end
      end
      written.pop
      creation = in_thread { create_card(evidence, key: "during:#{index}") }
      assert_nil creation.join(0.3), "#{name}: the creation must wait for the write"
      commit << true
      writer.value

      assert_equal :stale, creation.value.status, name
    end
    assert_equal 2, @board.cards.count, "only the reference and the card a person created"
  end

  test "a write that arrives while the creation decides waits and applies after it" do
    evidence = revision
    decided, commit = Queue.new, Queue.new

    creation = in_thread do
      ApplicationRecord.transaction do
        create_card(evidence, key: "first").tap do
          decided << true
          commit.pop
        end
      end
    end
    decided.pop
    edit = in_thread { Comment.find(@comment.id).update!(body: "También implementa la fuente") }
    assert_nil edit.join(0.3), "the edit must wait for the creation"
    commit << true

    assert_equal :created, creation.value.status
    edit.value
    assert_equal "También implementa la fuente", @comment.reload.body.to_plain_text
    assert_equal :stale, create_card(evidence, key: "second").status
  end

  test "a creation that fails before it commits leaves nothing, and its request can be sent again" do
    evidence = revision
    Card::ConditionalCreation.stubs(:create!).raises(ActiveRecord::StatementTimeout)

    assert_no_difference [ -> { @board.cards.count }, -> { @board.events.count }, -> { @user.account.reload.cards_count } ] do
      assert_raises(ActiveRecord::StatementTimeout) { create_card(evidence, key: "lost") }
    end
    Card::ConditionalCreation.unstub(:create!)

    assert_equal :created, create_card(evidence, key: "lost").status
    assert_equal :replayed, create_card(evidence, key: "lost").status
  end

  private
    def revision
      Board::CardEvidence.new(Board.find(@board.id)).revision
    end

    def create_card(revision, key:)
      body = { "key" => key, "revision" => revision, "title" => "Rediseño", "description" => "" }
      Card::ConditionalCreation::Request.perform(board: Board.find(@board.id), body: body, user: User.find(@user.id))
    end

    def simultaneously(*operations)
      ready, release = Queue.new, Queue.new
      threads = operations.map do |operation|
        in_thread do
          ready << true
          release.pop
          operation.call
        end
      end
      operations.each { ready.pop }
      operations.each { release << true }
      threads.map(&:value)
    end

    def in_thread
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Current.account = accounts("37s")
          Current.session = sessions(:david)
          yield
        ensure
          Current.clear_all
        end
      end.tap { (@threads ||= []) << it }
    end
end
