// server.ts（blogatto 静的サイト用）
import { join } from "node:path";

const DIST_DIR = "./dist";

Bun.serve({
  port: 3000,
  async fetch(req) {
    const url = new URL(req.url);
    let pathname = decodeURIComponent(url.pathname);

    // 候補パスを順に探す:
    // 1. そのままのファイル (例: /homepage.css, /feed.xml, /404NotFound.avif)
    // 2. ディレクトリ配下の index.html (例: /about -> /about/index.html, / -> /index.html)
    // 3. .html 付きファイル (例: /about -> /about.html)
    const candidates = pathname.endsWith("/")
      ? [join(DIST_DIR, pathname, "index.html")]
      : [
          join(DIST_DIR, pathname),
          join(DIST_DIR, pathname, "index.html"),
          join(DIST_DIR, `${pathname}.html`),
        ];

for (const filePath of candidates) {
      const file = Bun.file(filePath);
      if (await file.exists()) {
        const isHtml = filePath.endsWith(".html");
        return new Response(file, {
          headers: isHtml
            ? { "Cache-Control": "no-cache" }
            : { "Cache-Control": "public, max-age=3600" },
        });
      }
    }

    // 見つからない場合は 404.html をステータス 404 で返す
    const notFoundFile = Bun.file(join(DIST_DIR, "404.html"));
    if (await notFoundFile.exists()) {
      return new Response(notFoundFile, {
        status: 404,
        headers: { "Content-Type": "text/html; charset=utf-8" },
      });
    }

    return new Response("404 Not Found", { status: 404 });
  },
});

console.log("Listening on http://localhost:3000");
