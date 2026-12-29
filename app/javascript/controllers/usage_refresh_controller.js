import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

const REFRESH_AFTER = 60_000
const RETRY_LOADING_AFTER = 3_000
const OUTDATED_AFTER = 3 * 60_000
const TICK = 15_000

// Fizzy Custom #4109: reads its turbo-frame again every minute while the tab is
// visible. The server judges every date, so a frame that cannot be read for
// minutes is marked: expired evidence must not stay on screen as current.
export default class extends Controller {
  static targets = [ "loading" ]
  static values = { optional: Boolean, url: String }

  #timer
  #retry

  connect() {
    // On the element, not here: a permanent frame reconnects on every visit.
    this.element.dataset.loadedAt ||= Date.now()
    this.tick = this.tick.bind(this)
    this.#timer = setInterval(this.tick, TICK)
    document.addEventListener("visibilitychange", this.tick)
    this.tick()
  }

  disconnect() {
    clearInterval(this.#timer)
    clearTimeout(this.#retry)
    document.removeEventListener("visibilitychange", this.tick)
  }

  loadingTargetConnected() {
    this.#retryLoading()
  }

  tick() {
    const age = Date.now() - Number(this.element.dataset.loadedAt)

    this.element.toggleAttribute("data-outdated", age >= OUTDATED_AFTER)
    if (age >= REFRESH_AFTER && !document.hidden) this.#reload()
  }

  refresh(event) {
    event.preventDefault()
    this.#reload()
  }

  loaded() {
    this.element.dataset.loadedAt = Date.now()
    this.element.removeAttribute("data-outdated")
    if (this.hasLoadingTarget) this.#retryLoading()
  }

  // The answer has no frame to show. A server that failed keeps what is on
  // screen, which marks itself outdated; otherwise the person is no longer
  // allowed, or signed out.
  missing(event) {
    const { status } = event.detail.response
    event.preventDefault()

    if (status >= 500 || status === 429) {
      return
    } else if (this.optionalValue) {
      this.element.replaceChildren()
    } else {
      Turbo.visit(window.location.href, { action: "replace" })
    }
  }

  #retryLoading() {
    clearTimeout(this.#retry)
    this.#retry = setTimeout(() => this.#reload(), RETRY_LOADING_AFTER)
  }

  // A page frame is born without src. Setting it while disabled lets the first
  // read morph like the next ones, so the keyboard focus is not lost.
  #reload() {
    if (this.element.src) {
      this.element.reload()
    } else {
      this.element.disabled = true
      this.element.src = this.urlValue
      this.element.reload()
      this.element.disabled = false
    }
  }
}
