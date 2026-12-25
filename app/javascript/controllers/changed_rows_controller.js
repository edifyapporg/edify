import { Controller } from "@hotwired/stimulus"
import { flash } from "../helpers/flash"

// The meeting last shown: its page's id, the version shown of each of its rows, and the controller showing it. Kept
// outside the controller because saving a change on the page replaces the page's element, and its controller with it.
let shown = null

// Flashes the songs and talks on a meeting's page that were added or changed since the page last showed them, whoever
// changed them. Each row names its record and the record's version (MeetingsHelper#changed_row_data). Comparing versions
// needs no clock, so a page that was disconnected for a while still flashes what it missed. Opening a meeting flashes
// nothing, since the page hasn't shown it before.
export default class extends Controller {
  connect() {
    // Turbo's saved copy of the page, shown while the fresh one loads, doesn't count as showing it.
    if (document.documentElement.hasAttribute("data-turbo-preview")) return

    if (shown?.id === this.element.id) {
      shown.by = this
      this.compare()
    } else {
      shown = { id: this.element.id, versions: new Map(), by: this }
      this.rows.forEach(row => this.record(row))
    }
    // However the rows change: a live refresh, a section replaced after saving, or a form closed.
    this.observer = new MutationObserver(() => this.compare())
    this.observer.observe(this.element, { childList: true, subtree: true, attributeFilter: ["data-row-version"] })
  }

  // When the page's element was replaced, the new one's controller has taken over by the time this checks. Otherwise the
  // viewer has left the meeting, and coming back later is opening it again.
  disconnect() {
    this.observer?.disconnect()
    setTimeout(() => {
      if (shown?.by === this) shown = null
    })
  }

  // A row that goes away keeps its version, so closing a form that took its place doesn't flash it. A blank version is
  // one the page changed itself and has flashed already (drag_controller), so the next version is no news.
  compare() {
    if (shown?.by !== this) return

    for (const row of this.rows) {
      const before = shown.versions.get(row.dataset.row)
      if (before !== "" && before !== row.dataset.rowVersion) flash(row)
      this.record(row)
    }
  }

  record(row) {
    shown.versions.set(row.dataset.row, row.dataset.rowVersion)
  }

  get rows() {
    return this.element.querySelectorAll("[data-row]")
  }
}
