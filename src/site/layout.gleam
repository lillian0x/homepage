import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html

pub const site_url = "https://amau.cc"

pub const site_name = "lillian"

pub const site_description =
  "My corner of the internet. Notes and experiments on programming, design, and generative art."

pub const link_class =
  "underline decoration-line-strong underline-offset-4 hover:text-ink hover:decoration-ink"

/// 検索エンジンへのインデックス許可ポリシー（Bool の代わりにカスタム型で表現）。
pub type Indexing {
  Indexable
  NoIndex
}

/// ページの種別ごとに必要な追加メタデータを型レベルで分離する。
pub type PageKind {
  StandardPage
  ArticlePage(json_ld: String)
}

pub type PageMeta {
  PageMeta(
    title: String,
    description: String,
    path: String,
    image: Option(String),
    indexing: Indexing,
    kind: PageKind,
  )
}

// ブラウザがネイティブの Cross-Document View Transitions（@view-transition）に
// 対応している場合は重複アニメーションを防ぐため JS 側のインターセプトをスキップする。
const view_transition_script =
  "
if (!('CSSViewTransitionRule' in window) && 'startViewTransition' in document) {
  const navigate = async (url, pushHistory) => {
    const response = await fetch(url);
    const contentType = response.headers.get('content-type') || '';

    if (!response.ok || !contentType.includes('text/html')) {
      location.href = url;
      return;
    }

    const htmlText = await response.text();
    const nextDocument = new DOMParser().parseFromString(htmlText, 'text/html');
    const nextMain = nextDocument.querySelector('main');
    const nextHeader = nextDocument.querySelector('header');

    if (!nextMain || !nextHeader) {
      location.href = url;
      return;
    }

    document.startViewTransition(() => {
      document.title = nextDocument.title;
      document.querySelector('header').replaceWith(nextHeader);
      document.querySelector('main').replaceWith(nextMain);

      if (pushHistory) {
        history.pushState(null, '', url);
        window.scrollTo(0, 0);
      }

      nextMain.focus({ preventScroll: true });
    });
  };

  document.addEventListener('click', (event) => {
    const hasModifier = event.metaKey || event.ctrlKey || event.shiftKey || event.altKey;
    if (event.defaultPrevented || event.button !== 0 || hasModifier) return;

    const link = event.target.closest('a');
    if (!link) return;

    const isExternal = link.target === '_blank' || link.origin !== location.origin;
    const isFeed = link.pathname.endsWith('.xml');
    const isSamePageHash = link.pathname === location.pathname && Boolean(link.hash);

    if (isExternal || isFeed || isSamePageHash) return;

    event.preventDefault();
    navigate(link.href, true);
  });

  window.addEventListener('popstate', () => {
    navigate(location.href, false);
  });
}
"

const speculation_json =
  "{\"prerender\":[{\"where\":{\"href_matches\":\"/*\"},\"eagerness\":\"moderate\"}]}"

pub fn document_shell(meta: PageMeta, content: Element(Nil)) -> Element(Nil) {
  let canonical_url = case meta.path {
    "/" -> site_url <> "/"
    path -> site_url <> path
  }

  let og_type = case meta.kind {
    StandardPage -> "website"
    ArticlePage(_) -> "article"
  }

  let robots_meta = case meta.indexing {
    NoIndex -> [
      html.meta([
        attribute.name("robots"),
        attribute.content("noindex, nofollow"),
      ]),
    ]
    Indexable -> [
      html.link([attribute.rel("canonical"), attribute.href(canonical_url)]),
    ]
  }

  let og_image_meta = case meta.image {
    Some(image_path) -> {
      let full_image_url = case string.starts_with(image_path, "http") {
        True -> image_path
        False -> site_url <> image_path
      }
      [
        html.meta([
          attribute.attribute("property", "og:image"),
          attribute.content(full_image_url),
        ]),
        html.meta([
          attribute.name("twitter:card"),
          attribute.content("summary_large_image"),
        ]),
      ]
    }
    None -> [
      html.meta([
        attribute.name("twitter:card"),
        attribute.content("summary"),
      ]),
    ]
  }

  let json_ld_tag = case meta.kind {
    ArticlePage(schema) -> [
      element.unsafe_raw_html(
        "",
        "script",
        [attribute.type_("application/ld+json")],
        schema,
      ),
    ]
    StandardPage -> []
  }

  html.html([attribute.lang("ja")], [
    html.head(
      [],
      list.flatten([
        [
          html.meta([attribute.charset("utf-8")]),
          html.meta([
            attribute.name("viewport"),
            attribute.content("width=device-width, initial-scale=1"),
          ]),
          html.title([], meta.title),
          html.meta([
            attribute.name("description"),
            attribute.content(meta.description),
          ]),
          html.meta([
            attribute.attribute("property", "og:site_name"),
            attribute.content(site_name),
          ]),
          html.meta([
            attribute.attribute("property", "og:type"),
            attribute.content(og_type),
          ]),
          html.meta([
            attribute.attribute("property", "og:title"),
            attribute.content(meta.title),
          ]),
          html.meta([
            attribute.attribute("property", "og:description"),
            attribute.content(meta.description),
          ]),
          html.meta([
            attribute.attribute("property", "og:url"),
            attribute.content(canonical_url),
          ]),
          html.meta([
            attribute.attribute("property", "og:locale"),
            attribute.content("ja_JP"),
          ]),
        ],
        robots_meta,
        og_image_meta,
        [
          html.link([
            attribute.rel("icon"),
            attribute.href("/favicon.png"),
            attribute.type_("image/png"),
            attribute.attribute("sizes", "128x128"),
          ]),
          html.link([
            attribute.rel("apple-touch-icon"),
            attribute.href("/favicon.png"),
          ]),
          html.link([
            attribute.rel("stylesheet"),
            attribute.href("/style.css"),
          ]),
          html.link([
            attribute.rel("alternate"),
            attribute.type_("application/rss+xml"),
            attribute.title(site_name),
            attribute.href("/feed.xml"),
          ]),
          element.unsafe_raw_html(
            "",
            "script",
            [attribute.type_("speculationrules")],
            speculation_json,
          ),
          element.unsafe_raw_html("", "script", [], view_transition_script),
        ],
        json_ld_tag,
      ]),
    ),
    html.body(
      [
        attribute.class(
          "min-h-screen flex flex-col bg-paper text-ink max-w-4xl mx-auto px-6 py-10 md:px-16 md:py-16 antialiased selection:bg-ink selection:text-paper",
        ),
      ],
      [
        html.a(
          [
            attribute.href("#main-content"),
            attribute.class(
              "sr-only focus:not-sr-only focus:fixed focus:top-4 focus:left-4 focus:bg-paper focus:px-3 py-1.5 text-xs",
            ),
            attribute.lang("en"),
          ],
          [element.text("Skip to main content")],
        ),
        header(meta.path),
        html.main(
          [
            attribute.id("main-content"),
            attribute.tabindex(-1),
            attribute.class("flex-1 focus:outline-none"),
          ],
          [content],
        ),
        footer(),
      ],
    ),
  ])
}

/// 新しいタブで開く外部リンク（スクリーンリーダー用の補足テキスト付き）。
pub fn external_link(
  link_url: String,
  label: String,
  class_name: String,
) -> Element(Nil) {
  html.a(
    [
      attribute.href(link_url),
      attribute.target("_blank"),
      attribute.rel("noopener noreferrer"),
      attribute.class(class_name),
    ],
    [
      element.text(label),
      html.span([attribute.class("sr-only"), attribute.lang("en")], [
        element.text(", opens in a new tab"),
      ]),
    ],
  )
}

fn header(current_path: String) -> Element(Nil) {
  html.header(
    [
      attribute.class(
        "site-header flex items-center justify-between mb-20 md:mb-28",
      ),
    ],
    [
      html.a(
        [
          attribute.href("/"),
          ..case current_path == "/" {
            True -> [attribute.aria_current("page")]
            False -> []
          }
        ]
          |> list.append([attribute.class("text-xl font-bold tracking-tighter")]),
        [element.text(site_name)],
      ),
      html.nav([attribute.aria_label("Main navigation"), attribute.lang("en")], [
        html.ul(
          [attribute.class("flex items-center gap-6 text-sm text-ink-muted")],
          [
            nav_item("/articles", "Articles", current_path == "/articles"),
            nav_item("/categories", "Categories", current_path == "/categories"),
          ],
        ),
      ]),
    ],
  )
}

fn nav_item(href: String, label: String, is_current: Bool) -> Element(Nil) {
  let attributes = case is_current {
    True -> [
      attribute.href(href),
      attribute.aria_current("page"),
      attribute.class("text-ink font-medium"),
    ]
    False -> [
      attribute.href(href),
      attribute.class("hover:text-ink transition-colors"),
    ]
  }
  html.li([], [html.a(attributes, [element.text(label)])])
}

fn footer() -> Element(Nil) {
  html.footer(
    [
      attribute.class(
        "mt-24 md:mt-32 pt-8 border-t border-line flex flex-col sm:flex-row items-start sm:items-end justify-between gap-6 text-xs text-ink-muted leading-relaxed",
      ),
      attribute.lang("en"),
    ],
    [
      html.div([attribute.class("space-y-1 max-w-md")], [
        html.p([], [
          element.text("Code is licensed under "),
          external_link(
            "https://github.com/lillian0x/isc-omurice-ware",
            "ISC OMURICE-WARE",
            link_class,
          ),
          element.text(". Words and images are licensed under "),
          external_link(
            "https://creativecommons.org/licenses/by-sa/4.0/",
            "CC BY-SA 4.0",
            link_class,
          ),
          element.text(
            ". Quoted images remain the copyright of their respective authors.",
          ),
        ]),
        html.p([], [element.text("\u{00A9} 2026 " <> site_name)]),
      ]),
      html.nav([attribute.aria_label("footer navigation")], [
        html.ul([attribute.class("flex items-center gap-5 shrink-0")], [
          html.li([], [
            html.a([attribute.href("/feed.xml"), attribute.class(link_class)], [
              element.text("RSS"),
            ]),
          ]),
          html.li([], [
            external_link("https://github.com/lillian0x", "GitHub", link_class),
          ]),
          html.li([], [
            external_link(
              "https://codeberg.org/lillian0x",
              "Codeberg",
              link_class,
            ),
          ]),
          html.li([], [
            external_link(
              "https://nostx.io/lillian@amau.cc",
              "Nostr",
              link_class,
            ),
          ]),
        ]),
      ]),
    ],
  )
}
