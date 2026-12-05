// This file is automatically compiled by Webpack, along with any other files
// present in this directory. You're encouraged to place your actual application logic in
// a relevant structure within app/javascript and only use these pack files to reference
// that code so it'll be compiled.

import "@hotwired/turbo-rails"
require("@rails/activestorage").start()
require("local-time").start()

import "./channels/**/*_channel.js"
import "./controllers"

import * as bootstrap from "bootstrap"

import "./morph_guards"

// A page refresh that morphs (turbo:morph) can add elements after turbo:load, so tooltips and popovers are set up
// after both. getOrCreateInstance skips elements that already have one.
function initializeTooltipsAndPopovers() {
  document.querySelectorAll('[data-bs-toggle="tooltip"]').forEach(element => {
    bootstrap.Tooltip.getOrCreateInstance(element)
  })

  document.querySelectorAll('[data-bs-toggle="popover"]').forEach(element => {
    bootstrap.Popover.getOrCreateInstance(element)
  })
}

document.addEventListener("turbo:load", initializeTooltipsAndPopovers)
document.addEventListener("turbo:morph", initializeTooltipsAndPopovers)
