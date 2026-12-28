# The only writer of performance observations. It validates a bounded body
# before any lock, then decides under the card's write lock (an UPDATE of the
# card row first, because `with_lock` alone does not take a write lock on
# SQLite): the body must name the card's current board, and an obligation
# moves only forward, from `pending` (sequence 1) to its outcome (sequence 2).
# The same body again is a retry and answers the stored row; another body at
# the same or a lower sequence is refused. Nothing else on the card changes:
# no reopening, no comment, no event, so no notification.
#
# Contract and codes: docs/performance-observations.md.
class Card::PerformanceObservation::Write
  Result = Data.define(:status, :code, :observation, :details) do
    def success? = status.in?(%i[ created updated replayed ])
  end

  MAX_BODY_BYTES = 2.kilobytes
  MAX_PER_CARD = 50
  MAX_INTEGER = 2**53 - 1
  SCHEMA = 1

  KEY_FORMAT = /\A[0-9a-f]{64}\z/
  CHANNEL_FORMAT = /\A[a-z0-9][a-z0-9._-]{0,63}\z/
  # A board id exactly as Fizzy prints it.
  BOARD_ID_FORMAT = /\A[0-9a-z]{25}\z/
  TIME_FORMAT = Card::AutomaticWait::Declaration::TIME_FORMAT
  ATTRIBUTES = %w[ schema key board_id attempt channel due_at state sequence ].freeze
  # What names the obligation besides its key: an outcome must repeat it.
  OBLIGATION = %w[ schema key attempt channel due_at ].freeze

  def self.perform(card:, key:, body:, user:)
    new(card: card, key: key, body: body, user: user).perform
  end

  def self.valid_key?(key)
    key.is_a?(String) && key.match?(KEY_FORMAT)
  end

  def initialize(card:, key:, body:, user:)
    @card, @key, @body, @user = card, key, body, user
  end

  def perform
    errors = validate
    return invalid(errors) if errors.any?

    Card::PerformanceObservation.transaction do
      lock_card
      decide
    end
  rescue ActiveRecord::RecordNotUnique
    # Another write of the same key committed first: decide against it, under
    # the same lock as any other decision.
    Card::PerformanceObservation.transaction do
      lock_card
      decide
    end
  end

  private
    def decide
      return conflict(:board_mismatch) unless @body["board_id"] == @card.board_id

      observation = @card.performance_observations.find_by(key: @key)

      if observation.nil?
        create
      elsif observation.object == @body
        result(:replayed, observation)
      elsif observation.sequence > sequence
        conflict(:regression, observation)
      elsif observation.sequence == sequence
        conflict(:sequence_conflict, observation)
      elsif OBLIGATION.any? { observation.object[it] != @body[it] }
        conflict(:obligation_mismatch, observation)
      else
        save(observation, :updated)
      end
    end

    def create
      if @card.performance_observations.count >= MAX_PER_CARD
        conflict(:too_many_observations)
      else
        save(@card.performance_observations.new(key: @key), :created)
      end
    end

    def save(observation, status)
      observation.update!(board_id: @card.board_id, written_by: @user, state: @body["state"], sequence: sequence,
        due_at: parse_time(@body["due_at"]), body: @body.to_json)
      result(status, observation)
    end

    def lock_card
      Card.where(id: @card.id).update_all("number = number")
      @card.reload
    end

    def sequence = @body["sequence"]

    # ---- Validation of the body, before any lock ----

    def validate
      return [ error(:key, :invalid_format) ] unless self.class.valid_key?(@key)
      return [ error(:body, :not_an_object) ] unless @body.is_a?(Hash)

      errors = (@body.keys - ATTRIBUTES).sort.map { error(it, :unknown_property) }
      errors.concat((ATTRIBUTES - @body.keys).map { error(it, :missing) })
      return errors if errors.any?

      errors << error(:schema, :unsupported) unless @body["schema"] == SCHEMA && @body["schema"].is_a?(Integer)
      errors << error(:key, :key_mismatch) unless @body["key"] == @key
      errors << error(:board_id, :invalid_format) unless @body["board_id"].is_a?(String) && @body["board_id"].match?(BOARD_ID_FORMAT)
      errors << error(:attempt, :invalid_integer) unless integer?(@body["attempt"], min: 1)
      errors << error(:channel, :invalid_format) unless @body["channel"].is_a?(String) && @body["channel"].match?(CHANNEL_FORMAT)
      errors << error(:due_at, :invalid_date) unless parse_time(@body["due_at"])
      errors.concat(validate_state)
    end

    def validate_state
      expected = Card::PerformanceObservation::SEQUENCES[@body["state"]]

      if expected.nil?
        [ error(:state, :unknown_value) ]
      elsif !integer?(sequence, min: 1)
        [ error(:sequence, :invalid_integer) ]
      elsif sequence != expected
        [ error(:sequence, :state_mismatch) ]
      else
        []
      end
    end

    # Time.iso8601 rolls 30 February over to March: a date that does not read
    # back the same is invalid, not normalised.
    def parse_time(value)
      return unless value.is_a?(String) && value.match?(TIME_FORMAT)

      time = Time.iso8601(value)
      time.utc if time.strftime("%Y-%m-%dT%H:%M:%S") == value[0, 19]
    rescue ArgumentError
      nil
    end

    def integer?(value, min:)
      value.is_a?(Integer) && value >= min && value <= MAX_INTEGER
    end

    def error(attribute, code)
      { attribute: attribute.to_s, code: code.to_s }
    end

    def invalid(errors)
      result(:invalid, nil, code: :invalid, details: errors)
    end

    def conflict(code, observation = nil)
      details = observation ? { state: observation.state, sequence: observation.sequence } : nil
      result(:conflict, observation, code: code, details: details)
    end

    def result(status, observation, code: status, details: nil)
      Result.new(status: status, code: code, observation: observation, details: details)
    end
end
