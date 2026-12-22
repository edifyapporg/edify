import { Controller } from "@hotwired/stimulus"

// Shows a hidden row when its link is pressed, with the cursor in its first field, as the meeting page's Music form
// does for the song types a meeting often leaves out. Each link goes once its row is shown, and the links' line goes
// with the last of them.
export default class extends Controller {
  static targets = ["row", "links"]

  show({ currentTarget, params: { type } }) {
    const row = this.rowTargets.find(row => row.dataset.songType === type)
    if (!row) return

    row.classList.remove("d-none")
    row.querySelector("input")?.focus()
    currentTarget.remove()
    if (this.hasLinksTarget && !this.linksTarget.querySelector("button")) this.linksTarget.remove()
  }
}
