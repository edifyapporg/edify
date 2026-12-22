import { Controller } from "@hotwired/stimulus"

// A sheet along the bottom of the screen, as a <dialog>: the meeting page's "Move to another Sunday". It opens when its
// frame loads, and closes on Cancel, Escape, a tap outside it, or a choice being sent. On closing, the frame forgets
// what it loaded, so the same talk's menu can load it again.
export default class extends Controller {
  open() {
    if (!this.element.open) this.element.showModal()
  }

  close() {
    if (this.element.open) this.element.close()
  }

  // A tap on the dialog itself, not its contents, is a tap on the backdrop around it.
  closeOnBackdrop(event) {
    if (event.target === this.element) this.close()
  }

  forget() {
    this.element.querySelector("turbo-frame")?.removeAttribute("src")
  }
}
