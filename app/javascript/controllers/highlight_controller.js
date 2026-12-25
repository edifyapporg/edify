import {Controller} from "@hotwired/stimulus"

// Highlights the element pale blue for a moment, then fades the highlight out, when it was created or changed (created,
// in seconds) within the last few seconds (window, five by default) and after any time given as since. It checks again
// whenever created changes, as when a live refresh morphs the element in place rather than adding a new one.
export default class extends Controller {

    static values = {
        created: Number,
        since: Number,
        window: { type: Number, default: 5 },
    }

    // Stimulus calls this when the controller connects, and again whenever the attribute changes.
    createdValueChanged() {
        const now = Date.now() / 1000

        if (this.createdValue > Math.max(this.sinceValue, now - this.windowValue)) {
            this.flash()
        }
    }

    flash() {
        const element = this.element
        const onClass = "bg-primary-subtle"

        // Without the fade's transition first, an element flashed before would fade the highlight in, not show it.
        element.classList.remove("bg-highlight-faded")
        element.classList.add(onClass)

        setTimeout(function () {
            element.classList.remove(onClass)
            element.classList.add("bg-highlight-faded")
        }, 500)
    }
}
