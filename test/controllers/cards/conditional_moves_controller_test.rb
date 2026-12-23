require "test_helper"

# Authoring answers: docs/test-audits/handy-3925.md.
class Cards::ConditionalMovesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @card = cards(:logo)
    @triage, @in_progress, @review = columns(:writebook_triage), columns(:writebook_in_progress), columns(:writebook_review)
    @write = { "HTTP_AUTHORIZATION" => "Bearer #{identity_access_tokens(:davids_api_token).token}" }
    @read_only = { "HTTP_AUTHORIZATION" => "Bearer #{identity_access_tokens(:jasons_api_token).token}" }
  end

  test "the ordinary move does not compare the origin: a person's move in between is lost" do
    # The crossing of Handy #3925, on the operation that stays as it is: the
    # program read Triage, a person moved the card to Review, and the
    # program's move still lands.
    as_a_person { @card.triage_into(@review) }

    post card_triage_path(@card, column_id: @in_progress.id), as: :json, env: @write

    assert_response :no_content
    assert_equal @in_progress, @card.reload.column
  end

  test "moves a card that is still in the origin, with the ordinary event and webhook" do
    webhook = boards(:writebook).webhooks.create!(name: "Dédalo", url: "https://dedalo.example.com/hook", subscribed_actions: %w[ card_triaged ])

    move from: @triage, to: @in_progress, key: "dedalo:move-1"

    assert_response :created
    assert_equal "moved", response.parsed_body["result"]
    assert_equal({ "key" => "dedalo:move-1", "card_number" => 1, "from_column_id" => @triage.id, "to_column_id" => @in_progress.id,
      "moved_by_id" => users(:david).id, "moved_at" => @card.conditional_moves.sole.created_at.utc.iso8601(6) }, response.parsed_body["receipt"])
    assert_equal({ "number" => 1, "board_id" => @card.board_id, "state" => "active", "column_id" => @in_progress.id, "column_name" => "In progress" },
      response.parsed_body["card"])
    assert_equal @in_progress, @card.reload.column

    event = @card.events.find_by!(action: "card_triaged")
    assert_equal({ "column" => "In progress", "column_id" => @in_progress.id }, event.particulars["particulars"])
    assert_equal users(:david), event.creator
    assert_equal [ event ], webhook.deliveries.map(&:event)
  end

  test "a person who moved the card first wins: 409 with the current state and no move" do
    as_a_person { @card.triage_into(@review) }

    assert_no_difference -> { Event.count } do
      move from: @triage, to: @in_progress, key: "dedalo:move-1"
    end

    assert_response :conflict
    assert_equal({ "error" => "origin_mismatch",
      "card" => { "number" => 1, "board_id" => @card.board_id, "state" => "active", "column_id" => @review.id, "column_name" => "Review" } },
      response.parsed_body)
    assert_equal @review, @card.reload.column
    assert_empty Card::ConditionalMove.all
  end

  test "a closed card is not reopened nor moved" do
    @card.close(user: users(:kevin))

    assert_no_difference -> { Event.count } do
      move from: @triage, to: @in_progress, key: "dedalo:move-1"
    end

    assert_response :conflict
    assert_equal "card_closed", response.parsed_body["error"]
    assert_equal "closed", response.parsed_body.dig("card", "state")
    assert @card.reload.closed?
    assert_equal @triage, @card.column
    assert_empty Card::ConditionalMove.all
  end

  test "a card in Not Now is not resumed nor moved, even from Maybe?" do
    @card.postpone(user: users(:kevin))

    assert_no_difference -> { Event.count } do
      move from: nil, to: @in_progress, key: "dedalo:move-1"
    end

    assert_response :conflict
    assert_equal({ "number" => 1, "board_id" => @card.board_id, "state" => "postponed", "column_id" => nil, "column_name" => nil },
      response.parsed_body["card"])
    assert_equal "card_postponed", response.parsed_body["error"]
    assert @card.reload.postponed?
    assert_nil @card.column
  end

  test "Maybe? works as destination and as origin" do
    move from: @triage, to: nil, key: "dedalo:to-maybe"

    assert_response :created
    assert_nil @card.reload.column
    assert @card.events.exists?(action: "card_sent_back_to_triage")

    move from: nil, to: @review, key: "dedalo:from-maybe"

    assert_response :created
    assert_equal({ "from_column_id" => nil, "to_column_id" => @review.id }, response.parsed_body["receipt"].slice("from_column_id", "to_column_id"))
    assert_equal @review, @card.reload.column
  end

  test "after a cut, the same key and request answer the same receipt and do not move again" do
    move from: @triage, to: @in_progress, key: "dedalo:move-1"
    receipt = response.parsed_body["receipt"]
    as_a_person { @card.triage_into(@review) }

    assert_no_difference -> { Event.count } do
      move from: @triage, to: @in_progress, key: "dedalo:move-1"
    end

    assert_response :ok
    assert_equal "replayed", response.parsed_body["result"]
    assert_equal receipt, response.parsed_body["receipt"]
    assert_equal @review.id, response.parsed_body.dig("card", "column_id")
    assert_equal @review, @card.reload.column

    get card_conditional_move_path(@card, "dedalo:move-1"), env: @write
    assert_response :ok
    assert_equal receipt, response.parsed_body["receipt"]
  end

  test "the same key with another request is refused, on this card or another one" do
    move from: @triage, to: @in_progress, key: "dedalo:move-1"

    move from: @in_progress, to: @review, key: "dedalo:move-1"
    assert_response :unprocessable_entity
    assert_equal "key_reused", response.parsed_body["error"]
    assert_equal @in_progress, @card.reload.column

    other = cards(:text)
    move from: @in_progress, to: @in_progress, key: "dedalo:move-1", card: other
    assert_response :unprocessable_entity
    assert_equal "key_reused", response.parsed_body["error"]
    assert_equal 1, Card::ConditionalMove.count
  end

  test "a receipt is read by its key on its own card only" do
    move from: @triage, to: @in_progress, key: "dedalo:move-1"

    get card_conditional_move_path(cards(:text), "dedalo:move-1"), env: @write
    assert_response :not_found
    assert_equal "receipt_not_found", response.parsed_body["error"]

    get card_conditional_move_path(@card, "dedalo:never"), env: @write
    assert_response :not_found
  end

  test "a malformed request is refused before anything is read" do
    post card_conditional_moves_path(@card), params: { key: "dedalo:move-1", to_column_id: @in_progress.id }.to_json, headers: json_headers, env: @write
    assert_response :unprocessable_entity
    assert_equal [ { "attribute" => "from_column_id", "code" => "required" } ], response.parsed_body["details"]

    post card_conditional_moves_path(@card), headers: json_headers, env: @write,
      params: { key: "Dédalo move", from_column_id: @triage.id, to_column_id: @in_progress.id, column_id: @review.id }.to_json
    assert_response :unprocessable_entity
    assert_equal [ { "attribute" => "column_id", "code" => "unknown" }, { "attribute" => "key", "code" => "invalid" } ], response.parsed_body["details"]

    post card_conditional_moves_path(@card), headers: json_headers, env: @write,
      params: { key: "dedalo:move-1", from_column_id: @triage.id.upcase, to_column_id: "z" * 25 }.to_json
    assert_response :unprocessable_entity
    assert_equal [ { "attribute" => "from_column_id", "code" => "invalid" }, { "attribute" => "to_column_id", "code" => "invalid" } ],
      response.parsed_body["details"]

    other_board_column = boards(:private).columns.create!(name: "Ajena")
    move from: @triage, to: other_board_column, key: "dedalo:move-1"
    assert_response :unprocessable_entity
    assert_equal [ { "attribute" => "to_column_id", "code" => "unknown_column" } ], response.parsed_body["details"]

    assert_equal @triage, @card.reload.column
    assert_empty Card::ConditionalMove.all
  end

  test "a read-only token cannot move" do
    boards(:writebook).accesses.grant_to(users(:jason))

    move from: @triage, to: @in_progress, key: "dedalo:move-1", env: @read_only

    assert_response :unauthorized
    assert_equal @triage, @card.reload.column
  end

  private
    def as_a_person
      Current.session = sessions(:kevin)
      yield
    ensure
      Current.reset
    end

    def move(from:, to:, key:, card: @card, env: @write)
      post card_conditional_moves_path(card), params: { key: key, from_column_id: from&.id, to_column_id: to&.id }.to_json,
        headers: json_headers, env: env
    end

    def json_headers
      { "Content-Type" => "application/json", "Accept" => "application/json" }
    end
end
