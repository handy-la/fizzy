require "test_helper"

# Authoring answers: docs/test-audits/fizzy-custom-4099.md.
class Board::CardEvidenceTest < ActiveSupport::TestCase
  setup do
    Current.session = sessions(:kevin)
    @board = boards(:writebook)
    @card = cards(:logo)
    @comment = comments(:logo_agreement_kevin)
    @comment.update!(body: "Ejemplo del lector")
  end

  test "every card or comment write that can cover a source changes the revision" do
    tag = @card.account.tags.create!(title: "rediseño")
    elsewhere = boards(:private).cards.create!(title: "De otro tablero", status: "published", creator: users(:kevin))
    draft = @board.cards.create!(title: "Borrador", status: "drafted", creator: users(:kevin))

    {
      "a new card" => -> { @board.cards.create!(title: "Otra", status: "published", creator: users(:kevin)) },
      "a published draft" => -> { draft.publish },
      "a title" => -> { @card.update!(title: "Implementa 8493159917") },
      "a description" => -> { @card.update!(description: "Implementa 8493159917") },
      "a description edited again" => -> { @card.update!(description: "Implementa 8493162641") },
      "an image" => -> { @card.image.attach(io: file_fixture("moon.jpg").open, filename: "moon.jpg") },
      "a tag" => -> { @card.toggle_tag_with(tag.title) },
      "a tag removed" => -> { @card.toggle_tag_with(tag.title) },
      "a step" => -> { @card.steps.create!(content: "Paso") },
      "a new comment" => -> { @card.comments.create!(body: "También implementa el pendiente") },
      "an edited comment" => -> { @comment.update!(body: "También implementa 8493159917") },
      "a deleted comment" => -> { @comment.destroy! },
      "a column" => -> { @card.triage_into(columns(:writebook_review)) },
      "a deleted column" => -> { columns(:writebook_review).destroy! },
      "Not Now" => -> { @card.postpone },
      "back from Not Now" => -> { @card.resume },
      "Done" => -> { @card.close },
      "reopened" => -> { @card.reopen },
      "a comment on a closed card" => -> { cards(:shipping).comments.create!(body: "Cubre la fuente") },
      "a card moved in" => -> { elsewhere.move_to(@board) },
      "a card moved out" => -> { elsewhere.move_to(boards(:private)) },
      "a deleted card" => -> { cards(:text).destroy! }
    }.each do |name, write|
      assert_changes -> { revision }, name, &write
    end
  end

  test "a column deleted while its cards keep their updated_at changes the revision" do
    @card.triage_into(columns(:writebook_review))

    assert_changes -> { revision } do
      Card.where(id: @card.id).update_all(column_id: nil)
    end
  end

  test "what leaves the board's cards as they were keeps the revision" do
    access = accesses(:writebook_kevin)
    access.update!(accessed_at: 1.day.ago)

    {
      "reading it again" => -> { },
      "a person opening the board" => -> { access.accessed },
      "a card of another board" => -> { boards(:private).cards.create!(title: "Ajena", status: "published", creator: users(:kevin)) },
      "a draft only its creator sees" => -> { @board.cards.create!(title: "Borrador", status: "drafted", creator: users(:kevin)) }
    }.each do |name, write|
      assert_no_changes -> { revision }, name, &write
    end
  end

  test "names each published card once, in the state the card list shows it" do
    cards(:text).postpone
    @board.cards.create!(title: "Borrador", status: "drafted", creator: users(:kevin))

    numbers = Board::CardEvidence.new(@board).numbers

    assert_equal listed("all"), numbers[:open].sort
    assert_equal listed("closed"), numbers[:closed].sort
    assert_equal listed("not_now"), numbers[:not_now].sort
    assert_equal [ cards(:text).number ], numbers[:not_now]
    assert_equal [ cards(:shipping).number ], numbers[:closed]
    assert_equal @board.cards.published.pluck(:number).sort, numbers.values.flatten.sort
  end

  private
    def revision
      Board::CardEvidence.new(Board.find(@board.id)).revision
    end

    def listed(index)
      users(:kevin).filters.new(indexed_by: index, boards: [ @board ]).cards.map(&:number).sort
    end
end
