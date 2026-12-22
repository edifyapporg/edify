import { Controller } from "@hotwired/stimulus"

// Pages that listen for changes (see MeetingsHelper#listen_for_meeting_changes) refresh by morphing: Turbo fetches a
// fresh copy of the page in the background and changes the open page to match it, element by element. It is not a
// browser reload. Two things on the open page are the viewer's own and aren't in the fresh copy, so the morph leaves
// them alone. Attached to the page's body, which every morphed element is inside.
export default class extends Controller {
  // A form the viewer opened in a Turbo frame (adding a talk, editing a meeting) would be morphed back into the link
  // that opened it, losing what was typed. The frame keeps the form until it is saved or cancelled, which replaces the
  // frame. A frame that is going away entirely, such as a deleted meeting's, is still removed.
  // An open dialog, such as the meeting page's "Move to another Sunday" sheet, is kept as it is for the same reason.
  keepOpenForm(event) {
    const { currentElement, newElement } = event.detail
    if (newElement && currentElement.tagName === "TURBO-FRAME" && this.holdsOpenForm(currentElement)) {
      event.preventDefault()
    }
    if (newElement && currentElement.tagName === "DIALOG" && currentElement.open) event.preventDefault()
  }

  // Bootstrap tabs (a meeting's Talks, Music and Contributors) mark the chosen tab with classes and aria-selected. The
  // fresh copy always chooses the first tab, so those attributes keep the viewer's choice.
  keepChosenTab(event) {
    const tabPart = event.target.matches?.('[data-bs-toggle="tab"], .tab-pane')
    if (tabPart && ["class", "aria-selected"].includes(event.detail.attributeName)) {
      event.preventDefault()
    }
  }

  // The forms a viewer opens are the ones Escape cancels; delete buttons are forms too, but part of the page.
  holdsOpenForm(frame) {
    return Array.from(frame.querySelectorAll('form[data-controller~="escape-cancel"]'))
      .some(form => form.closest("turbo-frame") === frame)
  }
}
