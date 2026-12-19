// app/javascript/controllers/pages/trucks_form_controller.js
import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Connects to data-controller="pages--trucks-form"
export default class extends Controller {
  static targets = ["input", "tabLink", "scroll", "stickyFirst"]

  connect() {
    this.dirty = false
  }

  disconnect() {
    this.resizeObserver?.disconnect()
  }

  // #1404 作業分類の列を、作業日の列の幅だけ右に固定する
  stickyFirstTargetConnected(element) {
    this.resizeObserver?.disconnect()
    this.resizeObserver = new ResizeObserver(() => this.updateStickyLeft())
    this.resizeObserver.observe(element)
    this.updateStickyLeft()
  }

  updateStickyLeft() {
    if (!this.hasScrollTarget || !this.hasStickyFirstTarget) return

    this.scrollTarget.style.setProperty("--truck-sticky-left", `${this.stickyFirstTarget.offsetWidth}px`)
  }

  markDirty() {
    this.dirty = true
  }

  navigate(event) {
    if (!this.dirty) return

    event.preventDefault()
    const url = event.currentTarget.href

    window.popupConfirm("保存していませんが、よろしいですか？", (ok) => {
      if (ok) Turbo.visit(url)
    })
  }
}
