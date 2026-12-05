import { Controller } from "@hotwired/stimulus"

// "Show More" appends the next page without changing the URL, so a page refresh, which reloads the URL, would drop
// every page after the first. When a later page's pager arrives, this rewrites the URL to ask for everything loaded so
// far as one page (?limit=N) instead, without adding a history entry.
export default class extends Controller {
  static values = { limit: Number }

  connect() {
    const url = new URL(window.location.href)
    url.searchParams.delete("page")
    url.searchParams.set("limit", this.limitValue)
    window.history.replaceState(window.history.state, "", url)
  }
}
