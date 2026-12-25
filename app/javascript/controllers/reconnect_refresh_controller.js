import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Refreshes a page that listens for changes when its live connection comes back. The connection drops when a laptop
// sleeps, the network changes or a deploy restarts the server, and the changes broadcast in the meantime are never sent
// again, so the page would stay out of date until the next change. The refresh is the one a broadcast asks for: it
// morphs the page, keeping a form the viewer has open (morph_guard_controller).
//
// Wraps the page's stream source (see MeetingsHelper#listen_for_meeting_changes), which Turbo gives a connected
// attribute each time it connects. A morph removes the attribute, as the fresh copy of the page doesn't have it, but
// only connecting adds it. So the first time it's added is the page's own connection, and any later one a reconnection.
export default class extends Controller {
  connect() {
    this.connectedBefore = this.element.querySelector("[connected]") !== null
    this.observer = new MutationObserver(mutations => this.noticeConnections(mutations))
    this.observer.observe(this.element, { subtree: true, attributeFilter: ["connected"] })
  }

  disconnect() {
    this.observer.disconnect()
  }

  noticeConnections(mutations) {
    if (!mutations.some(({ target }) => target.hasAttribute("connected"))) return

    if (this.connectedBefore) Turbo.renderStreamMessage('<turbo-stream action="refresh"></turbo-stream>')
    this.connectedBefore = true
  }
}
