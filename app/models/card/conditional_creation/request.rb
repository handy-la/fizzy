# Creates a card only if the board still is as the program read it. The decision
# runs in one transaction that takes the write lock before it reads anything:
# an UPDATE of the account and board rows first, because `with_lock` alone does
# not take a write lock on SQLite (CLAUDE.md). Every write the evidence covers
# touches the board, so it either committed first and is seen, or waits. The
# account comes first, the order in which an ordinary creation takes them.
#
# The answer is kept in the same transaction, a rejection too: the same request
# always gets the same answer, and a late copy of a rejected one can't create.
# The creation itself is the ordinary one, with its event and webhooks.
#
# Contract and codes: docs/conditional-cards.md.
class Card::ConditionalCreation::Request
  Result = Data.define(:status, :code, :receipt, :card, :details)

  MAX_BODY_BYTES = 128.kilobytes
  KEY_FORMAT = /\A[a-z0-9][a-z0-9._:-]{0,63}\z/
  REVISION_FORMAT = /\A#{Board::CardEvidence::VERSION}:[0-9a-f]{64}\z/
  ATTRIBUTES = %w[ key revision title description ].freeze

  def self.perform(board:, body:, user:)
    new(board: board, body: body, user: user).perform
  end

  def initialize(board:, body:, user:)
    @board, @body, @user = board, body, user
  end

  def perform
    errors = validate
    return result(:invalid, details: errors) if errors.any?

    Card::ConditionalCreation.transaction do
      lock_board

      if !@user.boards.exists?(@board.id)
        result(:not_found, code: :board_not_found)
      elsif receipt = Card::ConditionalCreation.find_by(creator: @user, key: key)
        replay(receipt)
      elsif revision == Board::CardEvidence.new(@board).revision
        create
      else
        reject
      end
    end
  end

  private
    def validate
      if !@body.is_a?(Hash)
        [ error(:body, :not_an_object) ]
      else
        errors = (@body.keys - ATTRIBUTES).map { |attribute| error(attribute, :unknown) }
        errors.concat((ATTRIBUTES - @body.keys).map { |attribute| error(attribute, :required) })
        errors << error(:key, :invalid) if @body.key?("key") && !matches?(key, KEY_FORMAT)
        errors << error(:revision, :invalid) if @body.key?("revision") && !matches?(revision, REVISION_FORMAT)
        errors << error(:title, :invalid) if @body.key?("title") && !title?
        errors << error(:description, :invalid) if @body.key?("description") && !description.is_a?(String)
        errors
      end
    end

    def matches?(value, format)
      value.is_a?(String) && value.match?(format)
    end

    def title?
      title.is_a?(String) && title.present? && title.length <= Card.columns_hash["title"].limit
    end

    def key = @body["key"]
    def revision = @body["revision"]
    def title = @body["title"]
    def description = @body["description"]

    def lock_board
      Account.where(id: @board.account_id).update_all("updated_at = updated_at")
      Board.where(id: @board.id).update_all("updated_at = updated_at")
    end

    def replay(receipt)
      if receipt.request_digest != request_digest
        result(:invalid, code: :key_reused)
      elsif !receipt.created?
        result(:stale, code: :evidence_stale, receipt: receipt)
      elsif card = receipt.accessible_card
        result(:replayed, receipt: receipt, card: card)
      else
        result(:gone, code: :card_unavailable)
      end
    end

    def create
      card = @board.cards.create!(title: title, description: description, creator: @user, status: "published")
      result(:created, receipt: record(card), card: card)
    end

    def reject
      result(:stale, code: :evidence_stale, receipt: record(nil))
    end

    def record(card)
      Card::ConditionalCreation.create!(board: @board, creator: @user, key: key, request_digest: request_digest, card_id: card&.id)
    end

    def request_digest
      @request_digest ||= Digest::SHA256.hexdigest(JSON.generate([ @board.id, revision, title, description ]))
    end

    def error(attribute, code)
      { attribute: attribute.to_s, code: code.to_s }
    end

    def result(status, code: status, receipt: nil, card: nil, details: nil)
      Result.new(status: status, code: code, receipt: receipt, card: card, details: details)
    end
end
