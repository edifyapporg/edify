import { Controller } from "@hotwired/stimulus"
import * as bootstrap from "bootstrap"

// Shows a Bootstrap toast, such as the message with Undo after a talk is moved, and hides it after ten seconds.
export default class extends Controller {
  connect() {
    bootstrap.Toast.getOrCreateInstance(this.element, { delay: 10000 }).show()
  }

  disconnect() {
    bootstrap.Toast.getInstance(this.element)?.dispose()
  }
}
