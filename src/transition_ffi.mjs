export function run_transition(callback) {
  // View Transitions API に対応しているブラウザならアニメーション付きで実行
  if (typeof document !== "undefined" && document.startViewTransition) {
    document.startViewTransition(() => {
      callback();
    });
  } else {
    // 非対応ブラウザ（古い環境など）ではそのまま通常通り切り替える
    callback();
  }
}
