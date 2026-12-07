import { Controller } from "@hotwired/stimulus"
import * as bootstrap from "bootstrap"

// Sets up Bootstrap tooltips and popovers on the page's body: when each page is shown, and again after a page refresh
// that morphs, which can add elements. getOrCreateInstance skips elements that already have one.
export default class extends Controller {
  connect() {
    this.setUp()
  }

  setUp() {
    this.element.querySelectorAll('[data-bs-toggle="tooltip"]').forEach(element => {
      bootstrap.Tooltip.getOrCreateInstance(element)
    })

    this.element.querySelectorAll('[data-bs-toggle="popover"]').forEach(element => {
      bootstrap.Popover.getOrCreateInstance(element)
    })
  }
}
