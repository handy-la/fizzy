import { Turbo } from "@hotwired/turbo-rails"

// Turbo debounces session.refresh() before checking recentRequests. When a
// broadcast for this tab's own recent request arrives within the debounce
// window after an external refresh broadcast, it cancels the pending external
// refresh and then skips itself as a recent request. Ignore recent requests
// before debouncing so they cannot drop an external refresh.
const originalRefreshAction = Turbo.StreamActions.refresh

Turbo.StreamActions.refresh = function() {
  if (this.requestId && Turbo.session.recentRequests?.has(this.requestId)) return

  return originalRefreshAction.call(this)
}
