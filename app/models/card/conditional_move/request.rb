# Moves a card only if it is still active in the column the program read. The
# decision runs in one transaction that takes the write lock before it reads
# anything: an UPDATE of the card row first, because `with_lock` alone does not
# take a write lock on SQLite (CLAUDE.md). A person's move that committed first
# is seen and wins (409); one that comes later waits for the lock and applies
# after this move, as two people's moves do.
#
# The receipt is written in the same transaction. A retry with the same key and
# the same request answers that receipt and moves nothing, even if the card
# moved after it; the same key with another request is refused. The move itself
# is the ordinary one (Card#triage_into or Card#send_back_to_triage), so it
# records the same event and triggers the same webhooks.
#
# Contract and codes: docs/conditional-moves.md.
class Card::ConditionalMove::Request
  Result = Data.define(:status, :code, :receipt, :details) do
    def success? = status.in?(%i[ moved replayed ])
  end

  MAX_BODY_BYTES = 2.kilobytes
  KEY_FORMAT = /\A[a-z0-9][a-z0-9._:-]{0,63}\z/
  # The canonical form of a column id, exactly as Fizzy prints it. Another
  # spelling of the same id (upper case, fewer digits) would reach the same
  # column but would never match its receipt on a retry.
  COLUMN_ID_FORMAT = /\A[0-9a-z]{25}\z/
  ATTRIBUTES = %w[ key from_column_id to_column_id ].freeze

  def self.perform(card:, body:, user:)
    new(card: card, body: body, user: user).perform
  end

  def initialize(card:, body:, user:)
    @card, @body, @user = card, body, user
  end

  def perform
    errors = validate
    return invalid(errors) if errors.any?

    Card::ConditionalMove.transaction do
      lock_card
      receipt = Card::ConditionalMove.find_by(account_id: @card.account_id, key: key)

      if receipt
        replay(receipt)
      elsif to_column_id && destination.nil?
        invalid([ error(:to_column_id, :unknown_column) ])
      elsif (code = refusal)
        conflict(code)
      else
        move
      end
    end
  rescue ActiveRecord::RecordNotUnique
    # The same key was used at the same moment on another card of the account.
    replay(Card::ConditionalMove.find_by!(account_id: @card.account_id, key: key))
  end

  private
    def validate
      if !@body.is_a?(Hash)
        [ error(:body, :not_an_object) ]
      else
        errors = (@body.keys - ATTRIBUTES).map { |attribute| error(attribute, :unknown) }
        errors.concat((ATTRIBUTES - @body.keys).map { |attribute| error(attribute, :required) })
        errors << error(:key, :invalid) if @body.key?("key") && !(key.is_a?(String) && key.match?(KEY_FORMAT))
        %w[ from_column_id to_column_id ].each do |attribute|
          value = @body[attribute]
          errors << error(attribute, :invalid) unless value.nil? || column_id?(value)
        end
        errors
      end
    end

    def column_id?(value)
      value.is_a?(String) && value.match?(COLUMN_ID_FORMAT) && value.to_i(36) < 2**128
    end

    def key = @body["key"]
    def from_column_id = @body["from_column_id"]
    def to_column_id = @body["to_column_id"]

    def lock_card
      Card.where(id: @card.id).update_all("column_id = column_id")
      @card.reload
    end

    def replay(receipt)
      if receipt.same_request?(card: @card, from_column_id: from_column_id, to_column_id: to_column_id)
        result(:replayed, receipt)
      else
        result(:invalid, nil, code: :key_reused)
      end
    end

    # A closed card keeps its column but belongs to Done, so its state is
    # checked before its column.
    def refusal
      if @card.closed?
        :card_closed
      elsif @card.postponed?
        :card_postponed
      elsif !@card.published?
        :card_not_published
      elsif @card.column_id != from_column_id
        :origin_mismatch
      end
    end

    def destination
      @destination ||= @card.board.columns.find_by(id: to_column_id) if to_column_id
    end

    def move
      if destination
        @card.triage_into(destination)
      else
        @card.send_back_to_triage
      end

      receipt = @card.conditional_moves.create!(key: key, moved_by: @user, from_column_id: from_column_id, to_column_id: to_column_id)
      result(:moved, receipt)
    end

    def error(attribute, code)
      { attribute: attribute.to_s, code: code.to_s }
    end

    def invalid(errors)
      result(:invalid, nil, code: :invalid, details: errors)
    end

    def conflict(code)
      result(:conflict, nil, code: code)
    end

    def result(status, receipt, code: status, details: nil)
      Result.new(status: status, code: code, receipt: receipt, details: details)
    end
end
