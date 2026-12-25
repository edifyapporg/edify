import { Turbo } from "@hotwired/turbo-rails"

// Shows a note a field looks up when the leader leaves it, such as when a speaker last spoke, but never while a mouse
// button or finger is down. A leader who types a name and goes straight to Save leaves the field by pressing on Save.
// A note that appeared before the button came up would push Save down, the release would land somewhere else, and the
// browser would fire no click. A note that arrives while a press is held waits until it ends.

let pressing = false
let waiting = []

document.addEventListener("pointerdown", () => { pressing = true }, true)

for (const type of ["pointerup", "pointercancel"]) {
    document.addEventListener(type, () => {
        pressing = false
        // On the next turn, so the click this release makes lands first.
        setTimeout(() => {
            const notes = waiting
            waiting = []
            notes.forEach((show) => show())
        })
    }, true)
}

// Fetches the note's Turbo Stream from url with the given query, and shows it once no press is held.
export async function showLookupNote(url, query) {
    const response = await fetch(`${url}?${new URLSearchParams(query)}`, {
        headers: { Accept: "text/vnd.turbo-stream.html" },
    })
    if (!response.ok) return

    const stream = await response.text()
    const show = () => Turbo.renderStreamMessage(stream)
    pressing ? waiting.push(show) : show()
}
