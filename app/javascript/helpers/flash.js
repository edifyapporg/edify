// Highlights an element pale blue for a moment, then fades the highlight out, to point out a change.
export function flash(element) {
  // Without the fade's transition first, an element flashed before would fade the highlight in, not show it.
  element.classList.remove("bg-highlight-faded")
  element.classList.add("bg-primary-subtle")

  setTimeout(() => {
    element.classList.remove("bg-primary-subtle")
    element.classList.add("bg-highlight-faded")
  }, 500)
}
