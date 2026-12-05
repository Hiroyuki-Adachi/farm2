import { Controller } from "@hotwired/stimulus"

// タブで切り替えるフォームで、ブラウザの入力チェックに引っかかった欄が
// 非表示のタブにあるとき、そのタブを開く(開かないと何も表示されずに送信が止まる)
// 使い方: <form data-controller="form-tabs" data-action="invalid->form-tabs#showInvalid:capture">
export default class extends Controller {
  showInvalid(event) {
    // 1回の送信で複数の欄が invalid になるため、最初の欄のタブだけを開く
    if (this.handling) return
    this.handling = true
    setTimeout(() => { this.handling = false }, 0)

    const pane = event.target.closest(".tab-pane")
    if (!pane || pane.classList.contains("active")) return

    const button = this.element.querySelector(`[data-bs-target="#${pane.id}"]`)
    if (button) window.bootstrap.Tab.getOrCreateInstance(button).show()
  }
}
