import { Controller } from "@hotwired/stimulus"
import { fetch } from "@hotwired/turbo"
import Sortable from "sortablejs"

export default class extends Controller {
    static values = { url: String }

    connect() {
        this.sortable = Sortable.create(this.element, {
            animation: 150,
            handle: ".handle",
            onEnd: this.end.bind(this),
        })
    }

    // Turbo's fetch marks the request with an id, so this page skips the refresh that the move broadcasts. Without it,
    // a second quick drag could briefly snap back while the page refreshes from the first.
    async end(event) {
        const url = new URL(this.urlValue.replace(":id", event.item.dataset.id), window.location.href)
        url.searchParams.set("position", event.newIndex + 1)

        await fetch(url, {
            method: "PATCH",
            credentials: "same-origin",
            headers: {
                "Accept": "application/json",
                "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content,
            },
        })
    }
}
