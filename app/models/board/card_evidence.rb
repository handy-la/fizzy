# What a program read a board by: the numbers of its published cards in every
# state, and a revision that changes whenever one of them does. It is derived
# from the cards when it is asked for, so ordinary writes pay nothing and no
# board keeps an epoch.
#
# A card's updated_at stands for its title, description, image, tags, steps and
# comments: writing or deleting any of them touches the card in the same
# transaction. Its column, closure and postponement are named by id as well, as
# deleting a column empties its cards' column before it touches them.
#
# Contract: docs/conditional-cards.md.
class Board::CardEvidence
  VERSION = 1

  def initialize(board)
    @board = board
  end

  def revision
    "#{VERSION}:#{Digest::SHA256.hexdigest(JSON.generate([ @board.id, rows ]))}"
  end

  # The same three states as the card list: open, closed and not_now.
  def numbers
    { open: [], closed: [], not_now: [] }.tap do |numbers|
      rows.each { |_, number, _, _, closure_id, not_now_id| numbers[state(closure_id, not_now_id)] << number }
    end
  end

  private
    # One statement, so that the numbers and the revision are of one moment.
    def rows
      @rows ||= @board.cards.published.left_joins(:closure, :not_now).order(:id)
        .pluck(:id, :number, :updated_at, :column_id, "closures.id", "card_not_nows.id")
        .map { |id, number, updated_at, *states| [ id, number, updated_at.utc.iso8601(6), *states ] }
    end

    def state(closure_id, not_now_id)
      if closure_id
        :closed
      elsif not_now_id
        :not_now
      else
        :open
      end
    end
end
