let is_popstate = false;

window.addEventListener("popstate", () => {
  is_popstate = true;
});

export function set_title(title) {
  document.title = title;
}

export function handle_scroll_on_navigation() {
  if (is_popstate) {
    // ブラウザの戻る/進む時はフラグをリセットし、ブラウザ標準のスクロール復元に任せる
    is_popstate = false;
    return;
  }
  // 通常のリンククリック時は一番上へスクロール
  window.scrollTo(0, 0);
}
