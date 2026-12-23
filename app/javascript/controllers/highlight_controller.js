import {Controller} from "@hotwired/stimulus"

// Highlights the element pale blue for a moment when it was created in the last five seconds, then fades the highlight
// out.
export default class extends Controller {

    static values = { created: Number }

    connect() {
        const five_seconds_ago = Math.round(Date.now() / 1000) - 5
        const subjectElement = this.element
        const onClass = "bg-primary-subtle"

        if (this.createdValue > five_seconds_ago) {
            subjectElement.classList.add(onClass)

            setTimeout(function () {
                subjectElement.classList.remove(onClass);
                subjectElement.classList.add("bg-highlight-faded");
            }, 500);

        }
    }
}
