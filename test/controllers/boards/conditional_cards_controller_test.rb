require "test_helper"

# Authoring answers: docs/test-audits/fizzy-custom-4099.md.
class Boards::ConditionalCardsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @board = boards(:writebook)
    @write = { "HTTP_AUTHORIZATION" => "Bearer #{identity_access_tokens(:davids_api_token).token}" }
    @read_only = { "HTTP_AUTHORIZATION" => "Bearer #{identity_access_tokens(:jasons_api_token).token}" }
  end

  test "the ordinary creation does not look at the evidence: a card that covers the source in between is duplicated" do
    # The crossing of Fizzy Custom #4099, on the operation that stays as it is.
    evidence
    as_a_person { @board.cards.create!(title: "Implementa 8493159917", status: "published") }

    assert_difference -> { @board.cards.count } do
      post board_cards_path(@board), params: { card: { title: "Rediseño 8493159917" } }, as: :json, env: @write
    end
    assert_response :created
  end

  test "the evidence names the cards in every state and is not cached" do
    as_a_person { cards(:text).postpone }

    body = evidence

    assert_equal 1, body["version"]
    assert_equal @board.id, body["board_id"]
    assert_match(/\A1:[0-9a-f]{64}\z/, body["revision"])
    assert_equal [ cards(:logo), cards(:layout), cards(:buy_domain) ].map(&:number).sort, body["cards"]["open"].sort
    assert_equal [ cards(:shipping).number ], body["cards"]["closed"]
    assert_equal [ cards(:text).number ], body["cards"]["not_now"]
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "creates the card while the evidence holds, with the ordinary card, event and webhook" do
    webhook = @board.webhooks.create!(name: "Dédalo", url: "https://dedalo.example.com/hook", subscribed_actions: %w[ card_published ])

    assert_difference -> { @board.cards.published.count } => 1, -> { webhook.deliveries.count } => 1 do
      create_card
    end

    card = @board.cards.find_by!(title: "Rediseño")
    assert_response :created
    assert_equal "created", response.parsed_body["result"]
    assert_equal({ "number" => card.number, "board_id" => @board.id, "url" => card_url(card) }, response.parsed_body["card"])
    assert_equal({ "key" => "sales:8493159917:1", "outcome" => "created", "decided_at" => receipts.sole.created_at.utc.iso8601(6) },
      response.parsed_body["receipt"])
    assert_equal users(:david), card.creator
    assert_equal "Implementa <b>la fuente</b>", card.description.body.to_html
    assert_nil card.column
    assert_equal [ [ "card_published", users(:david) ] ], card.events.map { [ it.action, it.creator ] }
  end

  test "stale evidence is refused with no effect, and for good" do
    revision = evidence["revision"]
    comment = comments(:logo_agreement_kevin)
    as_a_person { comment.update!(body: "También implementa 8493159917") }

    assert_no_effects do
      create_card revision: revision
      assert_response :conflict
      assert_equal "evidence_stale", response.parsed_body["error"]
      assert_equal "rejected", response.parsed_body.dig("receipt", "outcome")
    end

    receipt = response.parsed_body["receipt"]
    get board_conditional_card_path(@board, "sales:8493159917:1"), env: @write
    assert_response :ok
    assert_equal({ "receipt" => receipt }, response.parsed_body)
  end

  test "a late copy of a rejected request creates nothing even when the board is back as it was" do
    revision = evidence["revision"]
    passing = as_a_person { @board.cards.create!(title: "De paso", status: "published") }
    create_card revision: revision
    assert_response :conflict
    as_a_person { passing.destroy! }
    assert_equal revision, evidence["revision"]

    assert_no_difference -> { Card.count } do
      create_card revision: revision
      assert_response :conflict
    end

    create_card revision: revision, key: "sales:8493159917:2"
    assert_response :created
  end

  test "each state's change makes the evidence stale" do
    {
      "an open card edited" => -> { cards(:logo).update!(description: "Cubre la fuente") },
      "a closed card edited" => -> { cards(:shipping).update!(description: "Cubre la fuente") },
      "a card sent to Not Now" => -> { cards(:text).postpone },
      "a Not Now card commented" => -> { cards(:text).comments.create!(body: "Cubre la fuente") },
      "a comment deleted" => -> { comments(:logo_agreement_kevin).destroy! },
      "a card moved out" => -> { cards(:layout).move_to(boards(:private)) },
      "a card moved in" => -> { cards(:layout).move_to(@board) }
    }.each_with_index do |(name, write), index|
      revision = evidence["revision"]
      as_a_person(&write)

      assert_no_difference -> { Card.count }, name do
        create_card revision: revision, key: "sales:state:#{index}"
        assert_response :conflict, name
      end
    end
  end

  test "after a lost answer, the same request answers the same card, wherever it went" do
    revision = evidence["revision"]
    create_card revision: revision
    created = response.parsed_body
    card = Card.find_by!(number: created.dig("card", "number"))
    as_a_person { card.triage_into(columns(:writebook_review)) }

    assert_no_effects do
      create_card revision: revision
      assert_response :ok
      assert_equal "replayed", response.parsed_body["result"]
      assert_equal created.values_at("receipt", "card"), response.parsed_body.values_at("receipt", "card")
    end

    get board_conditional_card_path(@board, "sales:8493159917:1"), env: @write
    assert_response :ok
    assert_equal created.slice("receipt", "card"), response.parsed_body
  end

  test "the same key with other data is refused, whatever became of it" do
    revision = evidence["revision"]
    create_card revision: revision
    create_card revision: "1:#{"0" * 64}", key: "sales:rejected"
    assert_response :conflict

    assert_no_effects do
      create_card revision: revision, title: "Otro título"
      assert_key_reused
      create_card revision: revision, description: "Otra"
      assert_key_reused
      create_card revision: evidence["revision"]
      assert_key_reused
      create_card revision: evidence["revision"], key: "sales:rejected"
      assert_key_reused
    end
  end

  test "a receipt whose card was deleted never creates it again" do
    revision = evidence["revision"]
    create_card revision: revision
    as_a_person { Card.find_by!(number: response.parsed_body.dig("card", "number")).destroy! }

    assert_no_difference -> { Card.count } do
      create_card revision: revision
    end
    assert_card_unavailable
    get board_conditional_card_path(@board, "sales:8493159917:1"), env: @write
    assert_card_unavailable
  end

  test "a receipt grants no access: neither to a card moved away nor to a board withdrawn" do
    revision = evidence["revision"]
    create_card revision: revision
    card = Card.find_by!(number: response.parsed_body.dig("card", "number"))
    as_a_person { card.move_to(boards(:private)) }

    create_card revision: revision
    assert_card_unavailable
    get board_conditional_card_path(@board, "sales:8493159917:1"), env: @write
    assert_card_unavailable

    as_a_person { card.move_to(@board) }
    accesses(:writebook_david).destroy!

    [ -> { create_card revision: revision }, -> { create_card revision: revision, key: "sales:other" },
      -> { get board_conditional_card_path(@board, "sales:8493159917:1"), env: @write },
      -> { get board_card_evidence_path(@board), env: @write } ].each do |request|
      assert_no_difference(-> { Card.count }, &request)
      assert_response :not_found
    end
  end

  test "access withdrawn after the board was found is seen inside the transaction" do
    accesses(:writebook_david).destroy!
    body = { "key" => "sales:1", "revision" => Board::CardEvidence.new(@board).revision, "title" => "Rediseño", "description" => "" }

    assert_no_difference -> { Card.count } do
      assert_equal :not_found, Card::ConditionalCreation::Request.perform(board: @board, body: body, user: users(:david)).status
    end
    assert_empty Card::ConditionalCreation.all
  end

  test "a board the user cannot reach, in this account or another, is not found" do
    [ boards(:private), boards(:miltons_wish_list) ].each do |board|
      get board_card_evidence_path(board), env: @write
      assert_response :not_found

      assert_no_difference -> { Card.count } do
        create_card board: board, revision: Board::CardEvidence.new(board).revision
      end
      assert_response :not_found
    end
  end

  test "a key belongs to its user: another one neither reads nor reuses it" do
    create_card
    number = response.parsed_body.dig("card", "number")

    sign_in_as :kevin
    get board_conditional_card_path(@board, "sales:8493159917:1")
    assert_response :not_found
    assert_equal "receipt_not_found", response.parsed_body["error"]

    create_card env: {}
    assert_response :created
    assert_not_equal number, response.parsed_body.dig("card", "number")
    assert_equal users(:kevin), Card.find_by!(number: response.parsed_body.dig("card", "number")).creator
  end

  test "a read-only token reads the evidence and creates nothing" do
    @board.accesses.grant_to(users(:jason))
    get board_card_evidence_path(@board), env: @read_only
    assert_response :ok

    assert_no_difference -> { Card.count } do
      create_card revision: response.parsed_body["revision"], env: @read_only
    end
    assert_response :unauthorized
  end

  test "a malformed request is refused and decides nothing" do
    good = { key: "sales:1", revision: evidence["revision"], title: "Rediseño", description: "" }

    {
      good.except(:revision) => [ %w[ revision required ] ],
      good.merge(column_id: "x") => [ %w[ column_id unknown ] ],
      good.merge(key: "Sales 1") => [ %w[ key invalid ] ],
      good.merge(revision: "2:#{"0" * 64}") => [ %w[ revision invalid ] ],
      good.merge(title: " ") => [ %w[ title invalid ] ],
      good.merge(title: "a" * 256) => [ %w[ title invalid ] ],
      good.merge(description: nil) => [ %w[ description invalid ] ],
      [ good ] => [ %w[ body not_an_object ] ]
    }.each do |body, details|
      post_json body.to_json
      assert_response :unprocessable_entity
      assert_equal "invalid", response.parsed_body["error"]
      assert_equal details, response.parsed_body["details"].map { it.values_at("attribute", "code") }
    end

    post_json good.to_json.sub("Rediseño", "\xFF")
    assert_response :bad_request
    post_json ""
    assert_response :bad_request
    assert_equal({ "error" => "invalid_json" }, response.parsed_body)
    post_json good.merge(description: "a" * 128.kilobytes).to_json
    assert_response :payload_too_large
    post board_conditional_cards_path(@board), params: good, env: @write
    assert_response :unsupported_media_type

    assert_empty Card::ConditionalCreation.all
    post_json good.to_json
    assert_response :created
  end

  test "a database that did not answer in time leaves the request undecided" do
    Card::ConditionalCreation::Request.any_instance.stubs(:perform).raises(ActiveRecord::StatementTimeout)

    create_card

    assert_response :service_unavailable
    assert_equal "busy", response.parsed_body["error"]
    assert_equal "1", response.headers["Retry-After"]
  end

  test "deleting the board deletes its receipts" do
    create_card
    assert_difference(-> { Card::ConditionalCreation.count }, -1) { as_a_person { @board.destroy! } }
  end

  private
    def as_a_person
      Current.account = accounts("37s")
      Current.session = sessions(:kevin)
      yield
    ensure
      Current.reset
    end

    def evidence
      get board_card_evidence_path(@board), env: @write
      assert_response :ok
      response.parsed_body
    end

    def create_card(board: @board, revision: evidence["revision"], key: "sales:8493159917:1", title: "Rediseño",
      description: "Implementa <b>la fuente</b>", env: @write)
      post_json({ key: key, revision: revision, title: title, description: description }.to_json, board: board, env: env)
    end

    def post_json(body, board: @board, env: @write)
      post board_conditional_cards_path(board), params: body, env: env,
        headers: { "Content-Type" => "application/json", "Accept" => "application/json" }
    end

    def receipts
      @board.conditional_creations
    end

    def assert_key_reused
      assert_response :unprocessable_entity
      assert_equal({ "error" => "key_reused" }, response.parsed_body)
    end

    def assert_card_unavailable
      assert_response :gone
      assert_equal({ "error" => "card_unavailable" }, response.parsed_body)
    end

    # Every row of every table but the receipts, and no job either.
    def assert_no_effects(&block)
      assert_no_enqueued_jobs do
        assert_no_changes(-> { rows }, &block)
      end
    end

    def rows
      connection = ApplicationRecord.connection
      (connection.tables - [ "card_conditional_creations" ]).index_with do |table|
        connection.uncached { connection.select_rows("SELECT * FROM #{connection.quote_table_name(table)}") }
      end
    end
end
