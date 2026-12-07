import { Controller } from "@hotwired/stimulus"
import * as bootstrap from "bootstrap"

const TOOLTIPS = '[data-bs-toggle="tooltip"]'
const POPOVERS = '[data-bs-toggle="popover"]'

// Sets up Bootstrap tooltips and popovers on the page's body when each page is shown.
//
// A page refresh that morphs needs more care. Setting up a tooltip moves its title into data-bs-original-title, which
// the fresh copy of the page doesn't have, so the morph would put the title back and remove data-bs-original-title,
// leaving the tooltip blank. Tooltips and popovers are therefore taken down before a morph, which restores their
// titles, and set up again after it, including on any elements the morph added.
export default class extends Controller {
  connect() {
    this.setUp()
  }

  setUp() {
    this.element.querySelectorAll(TOOLTIPS).forEach(element => bootstrap.Tooltip.getOrCreateInstance(element))
    this.element.querySelectorAll(POPOVERS).forEach(element => bootstrap.Popover.getOrCreateInstance(element))
  }

  tearDownBeforeMorph(event) {
    if (event.detail.renderMethod !== "morph") return

    this.element.querySelectorAll(TOOLTIPS).forEach(element => bootstrap.Tooltip.getInstance(element)?.dispose())
    this.element.querySelectorAll(POPOVERS).forEach(element => bootstrap.Popover.getInstance(element)?.dispose())
  }
}
