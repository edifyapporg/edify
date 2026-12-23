import {Controller} from "@hotwired/stimulus"

// Highlights the element for a moment when it was created in the last five seconds, then fades the highlight out. The
// element may name the class to highlight with (data-highlight-on-class); it's bg-highlight otherwise.
export default class extends Controller {

    static values = { created: Number }
    static classes = [ "on" ]

    connect() {
        const five_seconds_ago = Math.round(Date.now() / 1000) - 5
        const subjectElement = this.element
        const onClass = this.hasOnClass ? this.onClass : "bg-highlight"

        if (this.createdValue > five_seconds_ago) {
            subjectElement.classList.add(onClass)

            setTimeout(function () {
                subjectElement.classList.remove(onClass);
                subjectElement.classList.add("bg-highlight-faded");
            }, 500);

        }
    }
}
