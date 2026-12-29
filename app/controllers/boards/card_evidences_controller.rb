# The numbers of a board's cards in every state and the revision a program sends
# back to create a card on that evidence. Contract: docs/conditional-cards.md.
class Boards::CardEvidencesController < ApplicationController
  include BoardScoped

  def show
    evidence = Board::CardEvidence.new(@board)

    response.headers["Cache-Control"] = "no-store"
    render json: { version: Board::CardEvidence::VERSION, board_id: @board.id, revision: evidence.revision, cards: evidence.numbers }
  end
end
