# 1つのフォームの入力欄をタブで切り替えて表示する
# tabs は { タブID => { label: "表示名", attributes: [そのタブに置く属性] } }
# 入力エラーのある属性を含むタブに印を付け、最初のエラーのタブを開いて表示する
# エラーがなければ selected のタブ(タブIDの文字列も可)、なければ最初のタブを開く
module FormTabsHelper
  def form_tab_nav(record, tabs, prefix:, selected: nil)
    active = form_tab_active(record, tabs, selected)
    errored = form_tabs_with_errors(record, tabs)

    content_tag(:ul, class: "nav nav-tabs mb-3", role: "tablist") do
      safe_join(tabs.map do |id, tab|
        content_tag(:li, class: "nav-item", role: "presentation") do
          form_tab_button(id, tab[:label], prefix: prefix, active: id == active, error: errored.include?(id))
        end
      end)
    end
  end

  def form_tab_pane(record, tabs, id, prefix:, selected: nil, &)
    classes = ["tab-pane"]
    classes << "active" if form_tab_active(record, tabs, selected) == id
    content_tag(:div, id: "#{prefix}-#{id}", class: classes, role: "tabpanel", tabindex: 0,
                      aria: { labelledby: "#{prefix}-#{id}-tab" }, &)
  end

  private

  def form_tab_button(id, label, prefix:, active:, error:)
    badge = content_tag(:span, "!", class: "badge text-bg-danger ms-1", title: "入力エラーがあります") if error
    classes = ["nav-link"]
    classes << "active" if active
    classes << "text-danger" if error
    content_tag(:button, safe_join([label, badge].compact),
                type: "button", id: "#{prefix}-#{id}-tab", class: classes, role: "tab",
                data: { bs_toggle: "tab", bs_target: "##{prefix}-#{id}" },
                aria: { controls: "#{prefix}-#{id}", selected: active })
  end

  def form_tabs_with_errors(record, tabs)
    error_attributes = record.errors.attribute_names
    tabs.select { |_id, tab| tab[:attributes].intersect?(error_attributes) }.keys
  end

  def form_tab_active(record, tabs, selected = nil)
    selected_id = tabs.keys.find { |id| id.to_s == selected.to_s }
    form_tabs_with_errors(record, tabs).first || selected_id || tabs.keys.first
  end
end
