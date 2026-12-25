import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Asks again for a page refresh that Turbo dropped. Turbo ignores a refresh that comes while the page is loading, as
// when an assistant makes several changes in a row, and the load may have read the page before the latest change. Turbo
// doesn't say that it dropped one, so this remembers a refresh until a fetch of the page starts after it, which will
// have the change. If a load finishes first, the refresh was dropped, and the page asks for it again.
//
// Around the page's stream source (see MeetingsHelper#listen_for_meeting_changes), so only on pages that listen for
// changes.
export default class extends Controller {
  // A refresh this page's own request caused is one Turbo means to skip, as the page already shows the change.
  remember({ target }) {
    if (target.action !== "refresh" || Turbo.session.recentRequests.has(target.requestId)) return

    this.waiting = true
  }

  // Fetches for the page itself come from the document; those for frames, forms and prefetched links from their elements.
  settle({ target, detail }) {
    if (target === document.documentElement && detail.url.href === window.location.href) this.waiting = false
  }

  askAgain() {
    if (this.waiting) Turbo.renderStreamMessage('<turbo-stream action="refresh"></turbo-stream>')
  }
}
