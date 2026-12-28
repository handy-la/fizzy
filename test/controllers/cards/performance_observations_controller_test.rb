require "test_helper"

# Authoring answers: docs/test-audits/handy-4080.md.
class Cards::PerformanceObservationsControllerTest < ActionDispatch::IntegrationTest
  KEY = "a1" * 32
  OTHER_KEY = "b2" * 32

  setup do
    @card = cards(:shipping) # closed (Done)
    @write = { "HTTP_AUTHORIZATION" => "Bearer #{identity_access_tokens(:davids_api_token).token}" }
    @read_only = { "HTTP_AUTHORIZATION" => "Bearer #{identity_access_tokens(:jasons_api_token).token}" }
  end

  test "a missing record reads as null, and a written one reads back exactly as stored" do
    get card_performance_observation_path(@card, KEY), env: @write
    assert_response :ok
    assert_equal({ "card" => { "number" => 4, "board_id" => @card.board_id }, "observation" => nil }, response.parsed_body)

    # An offset other than Z: the stored object keeps the producer's spelling.
    pending = body("due_at" => "2027-01-01T06:00:00+06:00")
    put card_performance_observation_path(@card, KEY), params: pending.to_json, headers: json_headers, env: @write
    assert_response :created
    assert_equal({ "card" => { "number" => 4, "board_id" => @card.board_id }, "observation" => pending }, response.parsed_body)

    get card_performance_observation_path(@card, KEY), env: @write
    assert_response :ok
    assert_equal pending, response.parsed_body["observation"]
    assert_equal response.parsed_body.keys, %w[ card observation ]

    get card_performance_observation_path(@card, OTHER_KEY), env: @write
    assert_nil response.parsed_body["observation"]
  end

  test "an outcome after Done is stored without reopening, commenting or notifying" do
    closure = @card.closure
    put card_performance_observation_path(@card, KEY), params: body.to_json, headers: json_headers, env: @write

    assert_no_difference %w[ Event.count Comment.count Notification.count Webhook::Delivery.count ] do
      %w[ satisfied review_required inconclusive ].each_with_index do |state, index|
        key = index.zero? ? KEY : format("%064x", index)
        put card_performance_observation_path(@card, key), headers: json_headers, env: @write,
          params: body("key" => key, "state" => state, "sequence" => 2).to_json
        assert_response index.zero? ? :ok : :created
        assert_equal state, response.parsed_body.dig("observation", "state")
      end
    end

    @card.reload
    assert @card.closed?
    assert_equal closure, @card.closure
    assert_equal %w[ inconclusive review_required satisfied ], @card.performance_observations.pluck(:state).sort
  end

  test "the same write again is a retry: 200 with the stored object and no new write" do
    put card_performance_observation_path(@card, KEY), params: body.to_json, headers: json_headers, env: @write
    written_at = @card.performance_observations.sole.updated_at

    travel 1.minute do
      put card_performance_observation_path(@card, KEY), params: body.to_json, headers: json_headers, env: @write
    end

    assert_response :ok
    assert_equal body, response.parsed_body["observation"]
    assert_equal written_at, @card.performance_observations.sole.updated_at

    outcome = body("state" => "satisfied", "sequence" => 2)
    2.times { put card_performance_observation_path(@card, KEY), params: outcome.to_json, headers: json_headers, env: @write }
    assert_response :ok
    assert_equal outcome, response.parsed_body["observation"]
  end

  test "a step back or a different write at the same sequence is refused with 409" do
    put card_performance_observation_path(@card, KEY), params: body.to_json, headers: json_headers, env: @write

    put card_performance_observation_path(@card, KEY), params: body("due_at" => "2027-01-02T00:00:00Z").to_json, headers: json_headers, env: @write
    assert_response :conflict
    assert_equal({ "error" => "sequence_conflict", "details" => { "state" => "pending", "sequence" => 1 } }, response.parsed_body)

    put card_performance_observation_path(@card, KEY), headers: json_headers, env: @write,
      params: body("state" => "satisfied", "sequence" => 2, "channel" => "android").to_json
    assert_response :conflict
    assert_equal "obligation_mismatch", response.parsed_body["error"]

    put card_performance_observation_path(@card, KEY), params: body("state" => "satisfied", "sequence" => 2).to_json, headers: json_headers, env: @write
    assert_response :ok

    put card_performance_observation_path(@card, KEY), params: body("state" => "inconclusive", "sequence" => 2).to_json, headers: json_headers, env: @write
    assert_response :conflict
    assert_equal "sequence_conflict", response.parsed_body["error"]

    put card_performance_observation_path(@card, KEY), params: body.to_json, headers: json_headers, env: @write
    assert_response :conflict
    assert_equal({ "error" => "regression", "details" => { "state" => "satisfied", "sequence" => 2 } }, response.parsed_body)

    get card_performance_observation_path(@card, KEY), env: @write
    assert_equal body("state" => "satisfied", "sequence" => 2), response.parsed_body["observation"]
  end

  test "the body must name the card's board" do
    put card_performance_observation_path(@card, KEY), params: body("board_id" => boards(:private).id).to_json, headers: json_headers, env: @write

    assert_response :conflict
    assert_equal "board_mismatch", response.parsed_body["error"]
    assert_equal 0, Card::PerformanceObservation.count
  end

  test "state and sequence go together, and every other value is checked" do
    put card_performance_observation_path(@card, KEY), params: body("state" => "satisfied").to_json, headers: json_headers, env: @write
    assert_response :unprocessable_entity
    assert_equal [ { "attribute" => "sequence", "code" => "state_mismatch" } ], response.parsed_body["details"]

    put card_performance_observation_path(@card, KEY), params: body("sequence" => 2).to_json, headers: json_headers, env: @write
    assert_equal [ { "attribute" => "sequence", "code" => "state_mismatch" } ], response.parsed_body["details"]

    put card_performance_observation_path(@card, KEY), headers: json_headers, env: @write,
      params: body("schema" => 2, "key" => OTHER_KEY, "attempt" => 0, "channel" => "Web G2", "due_at" => "2027-02-30T00:00:00Z", "state" => "done").to_json
    assert_response :unprocessable_entity
    assert_equal [
      { "attribute" => "schema", "code" => "unsupported" },
      { "attribute" => "key", "code" => "key_mismatch" },
      { "attribute" => "attempt", "code" => "invalid_integer" },
      { "attribute" => "channel", "code" => "invalid_format" },
      { "attribute" => "due_at", "code" => "invalid_date" },
      { "attribute" => "state", "code" => "unknown_value" }
    ], response.parsed_body["details"]
    assert_equal 0, Card::PerformanceObservation.count
  end

  test "an unknown or missing property is refused, and the key must be 64 hex digits" do
    put card_performance_observation_path(@card, KEY), params: body("note" => "x").except("channel").to_json, headers: json_headers, env: @write
    assert_response :unprocessable_entity
    assert_equal [
      { "attribute" => "note", "code" => "unknown_property" },
      { "attribute" => "channel", "code" => "missing" }
    ], response.parsed_body["details"]

    put card_performance_observation_path(@card, KEY.upcase), params: body("key" => KEY.upcase).to_json, headers: json_headers, env: @write
    assert_response :unprocessable_entity
    assert_equal [ { "attribute" => "key", "code" => "invalid_format" } ], response.parsed_body["details"]

    get card_performance_observation_path(@card, "short"), env: @write
    assert_response :unprocessable_entity
  end

  test "the body must be JSON and bounded" do
    put card_performance_observation_path(@card, KEY), params: body, env: @write
    assert_response :unsupported_media_type

    put card_performance_observation_path(@card, KEY), params: body("channel" => "x" * 3.kilobytes).to_json, headers: json_headers, env: @write
    assert_response :payload_too_large

    put card_performance_observation_path(@card, KEY), params: "[]", headers: json_headers, env: @write
    assert_response :unprocessable_entity
    assert_equal [ { "attribute" => "body", "code" => "not_an_object" } ], response.parsed_body["details"]
  end

  test "a read-only token reads but cannot write" do
    boards(:writebook).accesses.grant_to(users(:jason))

    get card_performance_observation_path(@card, KEY), env: @read_only
    assert_response :ok

    put card_performance_observation_path(@card, KEY), params: body.to_json, headers: json_headers, env: @read_only
    assert_response :unauthorized
    assert_equal 0, Card::PerformanceObservation.count
  end

  test "a card on a board the user cannot access, or another user's draft, is not found" do
    Current.session = sessions(:kevin)
    private_card = boards(:private).cards.create!(title: "Privada", creator: users(:kevin), status: :published)
    draft = boards(:writebook).cards.create!(title: "Borrador", creator: users(:kevin), status: :drafted)
    Current.reset

    [ private_card, draft ].each do |card|
      get card_performance_observation_path(card, KEY), env: @write
      assert_response :not_found

      put card_performance_observation_path(card, KEY), params: body("board_id" => card.board_id).to_json, headers: json_headers, env: @write
      assert_response :not_found
    end
    assert_equal 0, Card::PerformanceObservation.count
  end

  test "a card number resolves inside the request's account, and another account refuses the identity" do
    initech_card = cards(:radio)

    put card_performance_observation_path(initech_card, KEY, script_name: "/#{accounts(:initech).external_account_id}"),
      params: body("board_id" => initech_card.board_id).to_json, headers: json_headers, env: @write
    assert_response :forbidden
    assert_equal 0, Card::PerformanceObservation.count
  end

  private
    def json_headers
      { "Content-Type" => "application/json", "Accept" => "application/json" }
    end

    def body(overrides = {})
      {
        "schema" => 1, "key" => KEY, "board_id" => @card.board_id, "attempt" => 1, "channel" => "web-g2",
        "due_at" => "2027-01-01T00:00:00Z", "state" => "pending", "sequence" => 1
      }.merge(overrides)
    end
end
