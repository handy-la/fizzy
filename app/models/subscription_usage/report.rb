# Fizzy Custom #4109: every subscription of the machine in one read, with the
# three providers always present: one the source says nothing about is unknown,
# not absent.
class SubscriptionUsage::Report
  delegate :status, :error, :read_at, to: :@result

  def initialize(source: SubscriptionUsage::Source.default)
    @result = source.read
  end

  def subscriptions
    @subscriptions ||= SubscriptionUsage::PROVIDERS.keys.flat_map do |provider|
      known.select { |subscription| subscription.provider == provider }.sort_by { |subscription| [ subscription.default_account? ? 0 : 1, subscription.account ] }
        .presence || [ SubscriptionUsage.unknown(provider) ]
    end
  end

  def find(id)
    subscriptions.find { |subscription| subscription.id == id } || raise(ActiveRecord::RecordNotFound)
  end

  def exhausted
    subscriptions.select(&:exhausted?)
  end

  def available?
    @result.snapshot.present?
  end

  def generated_at
    @result.snapshot&.generated_at
  end

  def reserve_percent
    @result.snapshot&.reserve_percent
  end

  def dropped
    @result.snapshot&.dropped.to_i
  end

  # Whether the provider has more than one account, so a name alone is not enough.
  def shared_provider?(subscription)
    subscriptions.count { |other| other.provider == subscription.provider } > 1
  end

  private
    def known
      @result.snapshot&.subscriptions || []
    end
end
