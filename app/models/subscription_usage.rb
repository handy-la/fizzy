# Fizzy Custom #4109: what is known now about one subscription of this machine.
# Dédalo measures; here every fact is judged by its own date, so a kept answer
# never presents expired evidence as current, and a read that failed never
# erases a confirmed limit still in force. Contract: docs/subscription-usage.md.
class SubscriptionUsage < Data.define(:provider, :account, :plan, :status, :error, :measured_at, :checked_at, :valid_until,
  :windows, :limits, :credits_in_use, :banked_resets)
  PROVIDERS = { "claude" => "Claude", "codex" => "Codex", "agy" => "AGY" }.freeze
  DEFAULT_ACCOUNT = "default"

  Window = Data.define(:name, :model, :blocks_account, :remaining_percent, :exhausted, :resets_at) do
    # Past its renewal the number describes a window that no longer exists.
    def renewed?
      resets_at.present? && resets_at.past?
    end
  end

  Limit = Data.define(:model, :confirmed_at, :expires_at) do
    def in_force?
      expires_at.future?
    end
  end

  BankedResets = Data.define(:available, :checked_at)

  # A confirmed limit in force: of the whole account (`model` nil) or of one
  # model. `renews_at` is nil when nobody said which window ran out, and
  # `evidence_until` is when Dédalo stops vouching for it: they are not the same.
  Exhaustion = Data.define(:model, :windows, :renews_at, :evidence_until)

  # A provider the source says nothing about.
  def self.unknown(provider, account: DEFAULT_ACCOUNT)
    new(provider:, account:, plan: nil, status: "unknown", error: nil, measured_at: nil, checked_at: nil,
      valid_until: nil, windows: [], limits: [], credits_in_use: nil, banked_resets: nil)
  end

  def id
    "#{provider}-#{account}"
  end

  def default_account?
    account == DEFAULT_ACCOUNT
  end

  def exhausted?
    account_exhaustion.present?
  end

  def account_exhaustion
    exhaustions.find { |exhaustion| exhaustion.model.nil? }
  end

  def model_exhaustions
    exhaustions.select(&:model)
  end

  # `current`, `stale`, `error` or `unknown`: how far the measurement can be trusted.
  def reading_state
    if status == "fresh" && valid_until&.past? && !measured_exhaustion?
      "stale"
    elsif status == "fresh"
      "current"
    else
      status
    end
  end

  def current?
    reading_state == "current"
  end

  # The one thing to say first. A confirmed limit outranks how old the reading
  # is, and a known low balance outranks another window with no number.
  def headline(reserve_percent)
    if exhausted?
      "exhausted"
    elsif !current?
      reading_state
    elsif below_reserve?(reserve_percent)
      "reserve"
    elsif unmeasured_windows.any? || binding_window.nil?
      "incomplete"
    else
      "available"
    end
  end

  def spent?(window)
    exhausted_windows.include?(window)
  end

  # The windows that stop the account and whose balance nobody knows now.
  def unmeasured_windows
    windows.select { |window| window.blocks_account && (window.remaining_percent.nil? || window.renewed?) }
  end

  # The open window with the least left among those that stop the account, or
  # nil when none has a number: absence is never zero.
  def binding_window
    windows.select { |window| window.blocks_account && window.remaining_percent && !window.renewed? }.min_by(&:remaining_percent)
  end

  def below_reserve?(reserve_percent)
    current? && !exhausted? && reserve_percent.present? && binding_window.present? && binding_window.remaining_percent < reserve_percent
  end

  private
    def exhaustions
      scopes = limiting_windows.map { |window| scope_of(window) } + limits.select(&:in_force?).map(&:model)
      scopes.uniq.map { |model| exhaustion_of(model) }
    end

    def exhaustion_of(model)
      spent = limiting_windows.select { |window| scope_of(window) == model }
      refusals = limits.select { |limit| limit.in_force? && limit.model == model }
      renewals = spent.map(&:resets_at)

      Exhaustion.new(model:, windows: spent, renews_at: (renewals.max if renewals.any? && renewals.all?),
        evidence_until: (refusals.map(&:expires_at) + spent.map { |window| evidence_end(window) }).max)
    end

    # A spent window that stops neither the account nor a named model is shown in
    # its row, but nobody confirmed what it limits.
    def limiting_windows
      exhausted_windows.select { |window| window.blocks_account || window.model }
    end

    # A spent window cannot refill before it renews, whatever happened to the
    # reads after it was measured.
    def exhausted_windows
      windows.select { |window| window.exhausted && evidence_end(window)&.future? }
    end

    def evidence_end(window)
      window.resets_at || valid_until
    end

    def scope_of(window)
      window.model unless window.blocks_account
    end

    def measured_exhaustion?
      exhausted_windows.any?(&:blocks_account)
    end
end
