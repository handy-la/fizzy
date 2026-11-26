class Notifier::CardEventNotifier < Notifier
  delegate :creator, to: :source
  delegate :board, to: :card

  private
    def recipients
      case source.action
      when "card_assigned"
        source.assignees.excluding(creator)
      when "card_published"
        card.assignees.excluding(creator)
      when "card_sent_back_to_triage", "card_postponed", "card_auto_postponed", "card_closed"
        User.none
      when "comment_created"
        card.watchers.without(creator, *source.eventable.scan_mentionees)
      when "card_triaged"
        entry_watchers.without(creator)
      else
        board.watchers.without(creator)
      end
    end

    def entry_watchers
      if column = entered_column
        column.entry_watchers
      else
        board.watchers
      end
    end

    # Events recorded before Handy #2957 name the column only by its name, so
    # they fall back to the column the card is in now.
    def entered_column
      board.columns.find_by(id: source.particulars.dig("particulars", "column_id") || card.column_id)
    end

    def card
      source.eventable
    end
end
