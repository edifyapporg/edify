import { Controller } from "@hotwired/stimulus"
import { showLookupNote } from "../helpers/lookup_note"

// Shows when the song typed was last sung before the meeting, in the message the field names: a form may have several,
// one for each song (the meeting page's Music form).
export default class extends Controller {

  static values = {
    date: String,
    messageId: String,
  }

  update() {
    showLookupNote("/unit/song_last_sung", {
      date: this.dateValue,
      title: this.element.value,
      message_id: this.messageIdValue,
    })
  }
}
