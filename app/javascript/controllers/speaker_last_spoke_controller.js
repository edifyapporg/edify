import { Controller } from "@hotwired/stimulus"
import { showLookupNote } from "../helpers/lookup_note"

// Shows when the speaker typed last spoke before the meeting, under the field.
export default class extends Controller {

  static values = {
    date: String,
  }

  update() {
    showLookupNote("/unit/speaker_last_spoke", {
      date: this.dateValue,
      name: this.element.value,
    })
  }
}
