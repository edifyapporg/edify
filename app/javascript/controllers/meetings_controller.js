import { Controller } from "@hotwired/stimulus"

// The frame beside the list on a wide screen that holds the open meeting (meetings/_pane).
const PANE = "meeting_pane"

// Scrolls the meetings list as it opens. On a phone, the window scrolls to Today. On a wide screen the list scrolls by
// itself beside the open meeting (meetings/_list), so it scrolls to that meeting's row, the selected one, leaving the
// window where it is.
//
// Also tells the server the viewer saw the list, when it opens and after each live refresh, so changes up to then no
// longer flash (MeetingsController#list_viewed). Only while the list is on screen: a meeting's page holds it hidden on a
// phone, and the server can't tell a phone from a wide screen. A page Turbo prefetched isn't shown, so isn't counted.
//
// On a wide screen, a row opens its meeting in the pane beside the list, leaving the list where it is, and the address
// follows. Whatever loads into the pane, a row or the meeting's earlier and later steps, its row becomes the selected
// one.
export default class extends Controller {
  static targets = [
    "todayIndicator",
  ]

  static values = { viewedUrl: String }

  connect() {
    if (getComputedStyle(this.element).overflowY === "auto") {
      this.scrollToSelected()
    } else {
      this.scrollTodayIntoView();
    }
    this.reportViewed()
  }

  reportViewed() {
    if (this.element.getClientRects().length === 0) return

    fetch(this.viewedUrlValue, {
      method: "PATCH",
      credentials: "same-origin",
      headers: { "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content },
    })
  }

  // Sends a clicked row's meeting to the pane while the pane shows, and to a page of its own when it doesn't, as on a
  // phone. Decided at the click, before Turbo reads the link, so a row a live update replaced or morphed still knows.
  openInPane(event) {
    const row = event.target.closest(".meeting-summary")
    if (!row) return

    if (this.paneShown) {
      // The pane on the list's page loads its first meeting lazily, so a phone never fetches it. Until that has loaded,
      // Turbo ignores a lazy frame's new address, and the click would be lost.
      document.getElementById(PANE).loading = "eager"
      row.dataset.turboFrame = PANE
      row.dataset.turboAction = "advance"
    } else {
      delete row.dataset.turboFrame
      delete row.dataset.turboAction
    }
  }

  // Selects the row of the meeting just loaded into the pane, and scrolls to it if it's out of the list's view.
  selectOpen(event) {
    if (event.target.id !== PANE) return

    const path = new URL(event.target.src, window.location.href).pathname
    for (const row of this.element.querySelectorAll(".meeting-summary")) {
      if (row.pathname === path) {
        row.setAttribute("aria-current", "true")
      } else {
        row.removeAttribute("aria-current")
      }
    }
    if (!this.selectedInView) this.scrollToSelected()
  }

  get paneShown() {
    const pane = document.getElementById(PANE)
    return pane !== null && pane.getClientRects().length > 0
  }

  get selectedInView() {
    const row = this.element.querySelector("[aria-current]")
    if (!row) return true

    const top = row.offsetTop - this.element.scrollTop
    return top >= 0 && top + row.offsetHeight <= this.element.clientHeight
  }

  // The selected row in the middle of the list, or as near as the list's ends allow.
  scrollToSelected() {
    const row = this.element.querySelector("[aria-current]")
    if (!row) return

    this.element.scrollTop = row.offsetTop - (this.element.clientHeight - row.offsetHeight) / 2
  }

  scrollTodayIntoView() {
    if (this.hasTodayIndicatorTarget) {
      let options = {
        rootMargin: "0px",
        threshold: [0.5],
      };

      let observer = new IntersectionObserver(this.scrollMore, options);
      observer.observe(this.todayIndicatorTarget);

      this.todayIndicatorTarget.scrollIntoView({behavior: "smooth", block: "end"})
    }
  }

  scrollMore(entries, observer) {
    // Scroll a little bit more when the entry comes into view
    entries.forEach(entry => {
      if (entry.intersectionRatio === 0) {
        entry.target.needsMore = true;
      }

      if (entry.target.needsMore && entry.intersectionRatio > 0) {
        window.scrollBy(0, 75);
        observer.unobserve(entry.target)
      }
    })
  }
}
