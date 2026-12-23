import { Controller } from "@hotwired/stimulus"

// Scrolls the meetings list as it opens. On a phone, the window scrolls to Today. On a wide screen the list scrolls by
// itself beside the open meeting (meetings/_list), so it scrolls to that meeting's row, the selected one, leaving the
// window where it is.
//
// Also tells the server the viewer saw the list, when it opens and after each live refresh, so changes up to then no
// longer flash (MeetingsController#list_viewed). Only while the list is on screen: a meeting's page holds it hidden on a
// phone, and the server can't tell a phone from a wide screen. A page Turbo prefetched isn't shown, so isn't counted.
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
