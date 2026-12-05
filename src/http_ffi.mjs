export async function fetch_json(url, on_success, on_error) {
  try {
    const res = await fetch(url);
    if (!res.ok) {
      on_error(`HTTP ${res.status}`);
      return;
    }
    const data = await res.json();
    on_success(data);
  } catch (err) {
    on_error(String(err));
  }
}
