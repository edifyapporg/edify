import { Controller } from "@hotwired/stimulus"
import { get } from "@rails/request.js";

// Shows when the song typed was last sung before the meeting, in the message the field names: a form may have several,
// one for each song (the meeting page's Music form).
export default class extends Controller {

  static values = {
    date: String,
    messageId: String,
  }

  update() {
    const url = "/unit/song_last_sung"

    get(url, {
      query: {
        date: this.dateValue,
        title: this.element.value,
        message_id: this.messageIdValue,
      },
      responseKind: "turbo-stream"
    })
  }
}
