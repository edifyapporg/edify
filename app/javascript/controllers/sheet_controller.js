import { Controller } from "@hotwired/stimulus"

const REDUCED_MOTION = "(prefers-reduced-motion: reduce)"

// A sheet along the bottom of the screen on a phone, or a dialog in the middle of a wider one, as a <dialog>: the
// meeting page's "Move to another Sunday". It opens when its frame loads, and closes on Cancel, Escape, a tap outside
// it, or a choice being sent. Closing plays the stylesheet's closing animation first (.closing on the dialog). On
// closing, the frame forgets what it loaded, so the same talk's menu can load it again.
export default class extends Controller {
  open() {
    if (!this.element.open) this.element.showModal()
  }

  close() {
    if (!this.element.open || this.element.classList.contains("closing")) return
    if (window.matchMedia(REDUCED_MOTION).matches) return this.element.close()

    this.element.classList.add("closing")
    this.element.addEventListener("animationend", () => {
      this.element.classList.remove("closing")
      this.element.close()
    }, { once: true })
  }

  // Escape, which would otherwise close the dialog at once, closes it with the animation.
  cancel(event) {
    event.preventDefault()
    this.close()
  }

  // A tap on the dialog itself, not its contents, is a tap on the backdrop around it.
  closeOnBackdrop(event) {
    if (event.target === this.element) this.close()
  }

  forget() {
    this.element.querySelector("turbo-frame")?.removeAttribute("src")
  }
}
