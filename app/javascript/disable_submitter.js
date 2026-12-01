// Disables a form's submit button once the browser submits the form, so a double-click doesn't send it twice.
//
// Turbo already does this for the forms it submits, and it stops the submit event before it reaches window. So
// this listener only sees forms that opt out of Turbo (data-turbo="false"), which the browser submits itself.
// Rails' f.submit adds data-disable-with; its text replaces the button label while the form is sent.

const DISABLED_BY_US = "submitterDisabled"

window.addEventListener("submit", (event) => {
  if (event.defaultPrevented) return

  const button = event.submitter
  if (!button || button.disabled) return

  // Wait a tick: the browser collects the form data right after this event, and leaves out a disabled button.
  setTimeout(() => {
    const replacement = button.dataset.disableWith
    if (replacement) {
      button.dataset.enableWith = button.tagName === "BUTTON" ? button.innerHTML : button.value
      if (button.tagName === "BUTTON") button.innerHTML = replacement
      else button.value = replacement
    }
    button.disabled = true
    button.dataset[DISABLED_BY_US] = "true"
  })
})

// Coming back with the Back button can restore the page as it was left, with the button still disabled.
window.addEventListener("pageshow", (event) => {
  if (!event.persisted) return

  document.querySelectorAll("[data-submitter-disabled]").forEach((button) => {
    if (button.dataset.enableWith !== undefined) {
      if (button.tagName === "BUTTON") button.innerHTML = button.dataset.enableWith
      else button.value = button.dataset.enableWith
      delete button.dataset.enableWith
    }
    button.disabled = false
    delete button.dataset[DISABLED_BY_US]
  })
})
