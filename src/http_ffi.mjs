export function do_fetch_json(url, on_success, on_error, retries = 3) {
  fetch(url)
    .then((res) => {
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      return res.json();
    })
    .then((data) => on_success(data))
    .catch((err) => {
      if (retries > 0) {
        const delay = (5 - retries) * 1200;
        setTimeout(() => do_fetch_json(url, on_success, on_error, retries - 1), delay);
      } else {
        // 完全にオフライン等の場合は、オンライン復帰時に1回だけ自動再試行する
        window.addEventListener(
          "online",
          () => do_fetch_json(url, on_success, on_error, 2),
          { once: true }
        );
        on_error(err.message || "Network error");
      }
    });
}

export function schedule_idle_prefetch(callback) {
  const conn = navigator.connection;
  if (conn) {
    if (conn.saveData) return;
    if (conn.effectiveType === "slow-2g" || conn.effectiveType === "2g") return;
  }

  if ("requestIdleCallback" in window) {
    window.requestIdleCallback(() => callback(), { timeout: 3000 });
  } else {
    setTimeout(() => callback(), 1000);
  }
}
