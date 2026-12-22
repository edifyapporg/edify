import { Controller } from "@hotwired/stimulus"

const MESSAGE = "You have unsaved changes. Leave this page and discard them?"

// Asks before leaving a page while a form the viewer opened in place (adding a talk, editing the program) holds changes
// that leaving would lose. Each field remembers the value it opened with, so a form left as it opened, or a field added
// and left blank, doesn't ask. Cancel and Escape replace only the form's frame, not the page, so they don't ask either.
// The browser's Back button can't be stopped: Turbo handles it without an event that can be cancelled. Attached to the
// page's body.
export default class extends Controller {
  // Turbo following a link off the page. A visit to the page already open is a live refresh, which keeps open forms
  // (morph_guard_controller), so it doesn't ask.
  confirmVisit(event) {
    if (new URL(event.detail.url, window.location.href).href === window.location.href) return
    if (this.hasUnsavedChanges() && !window.confirm(MESSAGE)) event.preventDefault()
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
  hasUnsavedChanges() {
    return Array.from(document.querySelectorAll('form[data-controller~="escape-cancel"]'))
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
