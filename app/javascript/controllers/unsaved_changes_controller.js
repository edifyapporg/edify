import { Controller } from "@hotwired/stimulus"

const MESSAGE = "You have unsaved changes. Leave this page and discard them?"
// A form's Cancel link, which Escape also presses (escape_cancel_controller).
const CANCEL_LINK = '[data-escape-cancel-target~="link"]'

// Asks before leaving a page while a form the viewer opened in place (adding a talk, editing the contributors) holds changes
// that leaving would lose, and before a link loads a frame holding such a form, as another meeting into the pane beside
// the meetings list. Each field remembers the value it opened with, so a form left as it opened, or a field added and
// left blank, doesn't ask. Cancel and Escape replace the form's frame on purpose, so they don't ask either. The
// browser's Back button can't be stopped: Turbo handles it without an event that can be cancelled. Attached to the
// page's body.
export default class extends Controller {
  // Turbo following a link off the page. A visit to the page already open is a live refresh, which keeps open forms
  // (morph_guard_controller), so it doesn't ask.
  confirmVisit(event) {
    if (new URL(event.detail.url, window.location.href).href === window.location.href) return
    if (this.hasUnsavedChanges() && !window.confirm(MESSAGE)) event.preventDefault()
  }

  // Turbo following a link into a frame. Loading a frame replaces what's in it without leaving the page, so
  // turbo:before-visit never fires. Only a frame holding a changed form asks: a link loading some other frame, such as
  // another section's form, loses nothing. A link that replaces the whole page is left to confirmVisit, so it asks once.
  confirmFrameLoad(event) {
    const link = event.target
    const frame = this.frameLoadedBy(link)
    if (!frame || link.matches(CANCEL_LINK)) return
    if (!this.hasUnsavedChanges(frame) || window.confirm(MESSAGE)) return

    event.preventDefault()
    // The frame listens for the click on the document, and would load anyway.
    event.stopPropagation()
    // Without Turbo, the browser would follow the link itself.
    event.detail.originalEvent.preventDefault()
  }

  // The frame a link loads, as Turbo chooses it: the one the link names, else the one it's in, unless that frame sends
  // its links to the whole page. None when the link replaces the whole page.
  frameLoadedBy(link) {
    const enclosing = link.closest("turbo-frame")
    const id = link.getAttribute("data-turbo-frame") || enclosing?.getAttribute("target")
    if (id === "_top") return null
    return (id && document.getElementById(id)) || enclosing
  }

  // A form being saved has nothing to lose, including when saving it leads off the page (editing a meeting on its own
  // page). Should it come back with errors, the form shown is a new one, which counts again.
  markSubmitted({ target }) {
    target.dataset.unsavedChangesSubmitted = ""
  }

  // Reloading or closing the tab, where the browser shows its own message.
  warnBeforeUnload(event) {
    if (this.hasUnsavedChanges()) {
      event.preventDefault()
      event.returnValue = ""
    }
  }

  // The forms a viewer opens are the ones Escape cancels (see morph_guard_controller).
  hasUnsavedChanges(within = document) {
    return Array.from(within.querySelectorAll('form[data-controller~="escape-cancel"]'))
      .filter(form => !("unsavedChangesSubmitted" in form.dataset))
      .some(form => Array.from(form.elements).some(field => this.changed(field)))
  }

  changed(field) {
    if (field.type === "hidden") return false
    if (field.type === "checkbox" || field.type === "radio") return field.checked !== field.defaultChecked
    if (field.tagName === "SELECT") return this.selectChanged(field)
    if (field.tagName === "TEXTAREA" || field.tagName === "INPUT") return field.value !== field.defaultValue
    return false
  }

  // A select with no option marked selected opens on its first option.
  selectChanged(select) {
    const options = Array.from(select.options)
    const opened = options.map(option => option.defaultSelected)
    if (!select.multiple && !opened.includes(true) && opened.length > 0) opened[0] = true
    return options.some((option, index) => option.selected !== opened[index])
  }
}
