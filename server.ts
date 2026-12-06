import { existsSync, statSync } from "node:fs";
import { join, normalize } from "node:path";

const DIST_DIR = join(import.meta.dir, "dist");
const PORT = Number(process.env.PORT ?? 3000);

Bun.serve({
  port: PORT,
  fetch(req) {
    const url = new URL(req.url);
    const pathname = decodeURIComponent(url.pathname);

    // パストラバーサル防止
    const safePath = normalize(pathname).replace(/^(\.\.(\/|\\|$))+/, "");
    const targetPath = safePath === "/" ? "index.html" : safePath.replace(/^\/+/, "");
    const filePath = join(DIST_DIR, targetPath);

    // 実在する「ファイル」ならそのまま返す
    if (existsSync(filePath) && statSync(filePath).isFile()) {
      const headers = new Headers();

      if (pathname.endsWith(".json")) {
        headers.set("Content-Type", "application/json; charset=utf-8");
        headers.set("Cache-Control", "public, max-age=60, stale-while-revalidate=3600");
      } else if (pathname.endsWith(".js") || pathname.endsWith(".mjs") || pathname.endsWith(".css")) {
        headers.set("Cache-Control", "public, max-age=31536000, immutable");
      } else {
        headers.set("Cache-Control", "no-cache");
      }

      return new Response(Bun.file(filePath), { headers });
    }

    // /data/ や拡張子付きリクエストが存在しない場合は SPA フォールバックせず 404 を返す
    if (pathname.startsWith("/data/") || pathname.includes(".")) {
      return new Response("Not Found", { status: 404 });
    }

    // SPA ルーティング用フォールバック（/articles/1, /about など）
    return new Response(Bun.file(join(DIST_DIR, "index.html")), {
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "no-cache",
      },
    });
  },
});

console.log(`Serving ${DIST_DIR} at http://127.0.0.1:${PORT}`);
