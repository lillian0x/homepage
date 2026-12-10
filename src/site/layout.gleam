import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import lustre/attribute.{class}
import lustre/element.{type Element, text}
import lustre/element/html
import site/components.{external_link, link_class}

pub const site_url = "https://amau.cc"

pub const site_name = "lillian"

pub const site_description =
  "My corner of the internet. Notes and experiments on programming, design, and generative art."

pub type PageMeta {
  PageMeta(
    title: String,
    description: String,
    path: String,
    og_type: String,
    image: Option(String),
    noindex: Bool,
    json_ld: Option(String),
  )
}

const view_transition_script =
  "if(!('CSSViewTransitionRule' in window)&&'startViewTransition' in document){const go=async(u,push)=>{const r=await fetch(u);const t=r.headers.get('content-type')||'';if(!r.ok||!t.includes('text/html')){location.href=u;return;}const d=new DOMParser().parseFromString(await r.text(),'text/html');const m=d.querySelector('main'),h=d.querySelector('header');if(!m||!h){location.href=u;return;}document.startViewTransition(()=>{document.title=d.title;document.querySelector('main').replaceWith(m);document.querySelector('header').replaceWith(h);if(push){history.pushState(null,'',u);window.scrollTo(0,0);}const nm=document.querySelector('main');if(nm)nm.focus({preventScroll:true});});};document.addEventListener('click',e=>{if(e.defaultPrevented||e.button!==0||e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;const a=e.target.closest('a');if(!a||a.target==='_blank'||a.origin!==location.origin||a.pathname.endsWith('.xml')||a.pathname===location.pathname&&a.hash)return;e.preventDefault();go(a.href,true);});window.addEventListener('popstate',()=>go(location.href,false));}"

const speculation_json =
  "{\"prerender\":[{\"where\":{\"href_matches\":\"/*\"},\"eagerness\":\"moderate\"}]}"

pub fn document_shell(meta: PageMeta, content: Element(Nil)) -> Element(Nil) {
  let canonical_url = case meta.path {
    "/" -> site_url <> "/"
    p -> site_url <> p
  }

  let robots_meta = case meta.noindex {
    True -> [
      html.meta([
        attribute.name("robots"),
        attribute.content("noindex, nofollow"),
      ]),
    ]
    False -> [
      html.link([attribute.rel("canonical"), attribute.href(canonical_url)]),
    ]
  }

  let og_image_meta = case meta.image {
    Some(img_path) -> {
      let full_img = case string.starts_with(img_path, "http") {
        True -> img_path
        False -> site_url <> img_path
      }
      [
        html.meta([
          attribute.attribute("property", "og:image"),
          attribute.content(full_img),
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

  let json_ld_tag = case meta.json_ld {
    Some(schema) -> [
      element.unsafe_raw_html(
        "",
        "script",
        [attribute.type_("application/ld+json")],
        schema,
      ),
    ]
    None -> []
  }

  html.html([attribute.lang("en")], [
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
            attribute.content(meta.og_type),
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
        class(
          "min-h-screen flex flex-col bg-paper text-ink max-w-4xl mx-auto px-6 py-10 md:px-16 md:py-16 antialiased selection:bg-ink selection:text-paper",
        ),
      ],
      [
        html.a(
          [
            attribute.href("#main-content"),
            class(
              "sr-only focus:not-sr-only focus:fixed focus:top-4 focus:left-4 focus:bg-paper focus:px-3 py-1.5 text-xs",
            ),
          ],
          [text("Skip to main content")],
        ),
        header(meta.path),
        html.main(
          [
            attribute.id("main-content"),
            attribute.tabindex(-1),
            class("flex-1 focus:outline-none"),
          ],
          [content],
        ),
        footer(),
      ],
    ),
  ])
}

fn header(current_path: String) -> Element(Nil) {
  html.header(
    [class("site-header flex items-center justify-between mb-20 md:mb-28")],
    [
      html.a(
        [
          attribute.href("/"),
          ..case current_path == "/" {
            True -> [attribute.aria_current("page")]
            False -> []
          }
        ]
          |> list.append([class("text-xl font-bold tracking-tighter")]),
        [text(site_name)],
      ),
      html.nav([attribute.aria_label("Main navigation")], [
        html.ul([class("flex items-center gap-6 text-sm text-ink-muted")], [
          nav_item("/about", "About", current_path == "/about"),
          nav_item(
            "/categories",
            "Categories",
            string.starts_with(current_path, "/categories"),
          ),
        ]),
      ]),
    ],
  )
}

fn nav_item(href: String, label: String, is_current: Bool) -> Element(Nil) {
  let attrs = case is_current {
    True -> [
      attribute.href(href),
      attribute.aria_current("page"),
      class("text-ink font-medium"),
    ]
    False -> [
      attribute.href(href),
      class("hover:text-ink transition-colors"),
    ]
  }
  html.li([], [html.a(attrs, [text(label)])])
}

fn footer() -> Element(Nil) {
  html.footer(
    [
      class(
        "mt-24 md:mt-32 pt-8 border-t border-line flex flex-col sm:flex-row items-start sm:items-end justify-between gap-6 text-xs text-ink-muted leading-relaxed",
      ),
    ],
    [
      html.div([class("space-y-1 max-w-md")], [
        html.p([], [
          text("Code is licensed under "),
          external_link(
            "https://opensource.org/licenses/MIT",
            "MIT",
            link_class,
          ),
          text(". Words and images are licensed under "),
          external_link(
            "https://creativecommons.org/licenses/by-sa/4.0/",
            "CC BY-SA 4.0",
            link_class,
          ),
          text(
            ". Quoted images remain the copyright of their respective authors.",
          ),
        ]),
        html.p([], [text("\u{00A9} 2026 " <> site_name)]),
      ]),
      html.nav([attribute.aria_label("footer navigation")], [
        html.ul([class("flex items-center gap-5 shrink-0")], [
          html.li([], [
            html.a([attribute.href("/feed.xml"), class(link_class)], [
              text("RSS"),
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
