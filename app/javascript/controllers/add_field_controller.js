import { Controller } from "@hotwired/stimulus"

// Adds another field to a list from its template, as the meeting page's Music form does for a second song of a type.
// The template's NEW_FIELD becomes a fresh name, so each added field and its message get ids of their own.
export default class extends Controller {
  static targets = ["list", "template"]

  add() {
    const html = this.templateTarget.innerHTML.replaceAll("NEW_FIELD", `new${Date.now()}`)
    this.listTarget.insertAdjacentHTML("beforeend", html)
    this.listTarget.lastElementChild.querySelector("input")?.focus()
  }
}
