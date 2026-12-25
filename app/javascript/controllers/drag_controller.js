import { Controller } from "@hotwired/stimulus"
import { fetch } from "@hotwired/turbo"
import Sortable from "sortablejs"

// Drag-to-reorder for a meeting's talks, by each talk's handle. While a talk is dragged, the copy under the pointer or
// finger is a lifted card (dragClass), and the place it will land is an empty dashed slot (ghostClass); see
// utilities/_sortable. The copy is Sortable's own (forceFallback) rather than the browser's faint snapshot, so it can be
// styled, and looks the same in every browser. A talk dropped in a new place flashes, as a changed row does on the
// meetings list.
export default class extends Controller {
    static values = { url: String }

    connect() {
        this.sortable = Sortable.create(this.element, {
            animation: 150,
            handle: ".handle",
            forceFallback: true,
            fallbackOnBody: true,
            fallbackOpacity: 1,
            ghostClass: "drag-slot",
            dragClass: "drag-card",
            onEnd: this.end.bind(this),
        })
    }

    // Turbo's fetch marks the request with an id, so this page skips the refresh that the move broadcasts. Without it,
    // a second quick drag could briefly snap back while the page refreshes from the first.
    async end(event) {
        const url = new URL(this.urlValue.replace(":id", event.item.dataset.id), window.location.href)
        url.searchParams.set("position", event.newIndex + 1)

        const response = await fetch(url, {
            method: "PATCH",
            credentials: "same-origin",
            headers: {
                "Accept": "application/json",
                "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content,
            },
        })
        if (response.ok && event.newIndex !== event.oldIndex) this.flash(event.item.firstElementChild)
    }

    // The same pale blue, fading out, as highlight_controller's.
    flash(row) {
        row.classList.remove("bg-highlight-faded")
        row.classList.add("bg-primary-subtle")
        setTimeout(() => {
            row.classList.remove("bg-primary-subtle")
            row.classList.add("bg-highlight-faded")
        }, 500)
    }
}
