import blogatto/config
import blogatto/config/feed/rss
import blogatto/config/post as post_config
import blogatto/config/robots
import blogatto/config/sitemap
import blogatto/post.{type Post}
import envoy
import gleam/dict
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/result
import gleam/string
import gleam/time/calendar
import gleam/time/timestamp
import lustre/attribute.{class}
import lustre/element.{type Element, text}
import lustre/element/html

const site_url = "https://lillian0x.github.io/homepage"

const site_name = "lillian"

const site_description =
  "My corner of the internet. Notes and experiments on programming, design, and generative art."

const known_categories = ["Programming", "Design", "Art"]

type PageMeta {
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

fn get_base_href() -> String {
  case envoy.get("BASE_PATH") {
    Ok(bp) if bp != "" -> bp
    _ -> "/"
  }
}

fn rel_path(path: String) -> String {
  case string.starts_with(path, "/") {
    True -> string.drop_start(path, 1)
    False -> path
  }
}

pub fn config() -> config.Config(Nil) {
  let articles_cfg =
    post_config.default()
    |> post_config.path("./content/articles")
    |> post_config.route_prefix("articles")
    |> post_config.p(fn(attrs, children) {
      html.p(
        [
          class("text-sm md:text-base leading-relaxed text-neutral-800"),
          ..dict_to_attrs(attrs)
        ],
        children,
      )
    })
    |> post_config.h2(fn(attrs, id, children) {
      html.h2(
        [
          attribute.id(id),
          class(
            "text-lg md:text-xl font-semibold tracking-tight text-neutral-900 pt-6",
          ),
          ..dict_to_attrs(attrs)
        ],
        children,
      )
    })
    |> post_config.pre(fn(attrs, children) {
      html.pre(
        [
          class(
            "my-6 p-4 rounded-md border border-neutral-200 bg-neutral-50 overflow-x-auto text-xs md:text-sm font-mono leading-relaxed text-neutral-800",
          ),
          ..dict_to_attrs(attrs)
        ],
        children,
      )
    })
    |> post_config.a(fn(attrs, href, title, children) {
      let resolved_href = case string.starts_with(href, "/") {
        True -> rel_path(href)
        False -> href
      }
      let title_attrs = case title {
        Some(t) -> [attribute.title(t)]
        None -> []
      }
      html.a(
        list.flatten([
          [
            attribute.href(resolved_href),
            class(
              "underline decoration-neutral-300 underline-offset-4 hover:decoration-neutral-800",
            ),
          ],
          title_attrs,
          dict_to_attrs(attrs),
        ]),
        children,
      )
    })
    |> post_config.img(fn(attrs, src, alt, title) {
      let resolved_src = case string.starts_with(src, "/") {
        True -> rel_path(src)
        False -> src
      }
      let title_attrs = case title {
        Some(t) -> [attribute.title(t)]
        None -> []
      }

      let img_tag =
        html.img(
          list.flatten([
            [
              attribute.src(resolved_src),
              attribute.alt(alt),
              attribute.attribute("loading", "lazy"),
              attribute.attribute("decoding", "async"),
            ],
            title_attrs,
            dict_to_attrs(attrs),
          ]),
        )

      let lower = string.lowercase(resolved_src)
      case
        string.ends_with(lower, ".png")
        || string.ends_with(lower, ".jpg")
        || string.ends_with(lower, ".jpeg")
      {
        True ->
          html.picture([], [
            html.source([
              attribute.srcset(resolved_src <> ".generated.avif"),
              attribute.type_("image/avif"),
            ]),
            html.source([
              attribute.srcset(resolved_src <> ".generated.webp"),
              attribute.type_("image/webp"),
            ]),
            img_tag,
          ])
        False -> img_tag
      }
    })
    |> post_config.template(fn(p, all_posts) { article_page(p, all_posts) })

  let base_cfg =
    config.new(site_url)
    |> config.output_dir("./dist")
    |> config.static_dir("./assets")
    |> config.post(articles_cfg)
    |> config.route("/", home_page)
    |> config.route("/about", fn(_) { about_page() })
    |> config.route("/categories", categories_page)
    |> config.route("/404.html", fn(_) { not_found_page() })
    |> config.rss_feed(
      rss.new(site_name, site_url, site_description)
      |> rss.output("feed.xml"),
    )
    |> config.sitemap(sitemap.new("/sitemap.xml"))
    |> config.robots(robots.new(site_url <> "/sitemap.xml"))

  list.fold(known_categories, base_cfg, fn(acc, cat) {
    let slug = string.lowercase(cat)
    config.route(acc, "/categories/" <> slug, fn(posts) {
      category_detail_page(cat, posts)
    })
  })
}

fn dict_to_attrs(
  attrs: dict.Dict(String, String),
) -> List(attribute.Attribute(Nil)) {
  attrs
  |> dict.to_list()
  |> list.map(fn(pair) { attribute.attribute(pair.0, pair.1) })
}

fn document_shell(meta: PageMeta, content: Element(Nil)) -> Element(Nil) {
  let base_href = get_base_href()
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

  let speculation_json =
    "{\"prerender\":[{\"where\":{\"href_matches\":\""
    <> base_href
    <> "*\"},\"eagerness\":\"moderate\"}]}"

  html.html([attribute.lang("en")], [
    html.head(
      [],
      list.flatten([
        [
          html.meta([attribute.charset("utf-8")]),
          html.base([attribute.href(base_href)]),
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
            attribute.href("favicon.png"),
            attribute.type_("image/png"),
            attribute.attribute("sizes", "128x128"),
          ]),
          html.link([
            attribute.rel("apple-touch-icon"),
            attribute.href("favicon.png"),
          ]),
          html.link([
            attribute.rel("stylesheet"),
            attribute.href("style.css"),
          ]),
          html.link([
            attribute.rel("alternate"),
            attribute.type_("application/rss+xml"),
            attribute.title(site_name),
            attribute.href("feed.xml"),
          ]),
          element.unsafe_raw_html(
            "",
            "script",
            [attribute.type_("speculationrules")],
            speculation_json,
          ),
          element.unsafe_raw_html(
            "",
            "script",
            [],
            "if(!('CSSViewTransitionRule' in window)&&'startViewTransition' in document){const go=async(u,push)=>{const r=await fetch(u);const t=r.headers.get('content-type')||'';if(!r.ok||!t.includes('text/html')){location.href=u;return;}const d=new DOMParser().parseFromString(await r.text(),'text/html');const m=d.querySelector('main'),h=d.querySelector('header');if(!m||!h){location.href=u;return;}document.startViewTransition(()=>{document.title=d.title;document.querySelector('main').replaceWith(m);document.querySelector('header').replaceWith(h);if(push){history.pushState(null,'',u);window.scrollTo(0,0);}const nm=document.querySelector('main');if(nm)nm.focus({preventScroll:true});});};document.addEventListener('click',e=>{if(e.defaultPrevented||e.button!==0||e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;const a=e.target.closest('a');if(!a||a.target==='_blank'||a.origin!==location.origin||a.pathname.endsWith('.xml')||a.pathname===location.pathname&&a.hash)return;e.preventDefault();go(a.href,true);});window.addEventListener('popstate',()=>go(location.href,false));}",
          ),
        ],
        json_ld_tag,
      ]),
    ),
    html.body(
      [
        class(
          "min-h-screen flex flex-col bg-white text-neutral-900 max-w-4xl mx-auto px-6 py-10 md:px-16 md:py-16 antialiased selection:bg-neutral-900 selection:text-white",
        ),
      ],
      [
        html.a(
          [
            attribute.href("#main-content"),
            class(
              "sr-only focus:not-sr-only focus:fixed focus:top-4 focus:left-4 focus:bg-white focus:px-3 py-1.5 text-xs",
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

fn home_page(posts: List(Post(Nil))) -> Element(Nil) {
  let sorted = sort_posts(posts)

  let years =
    sorted
    |> list.map(post_year)
    |> list.unique()

  let year_sections =
    list.map(years, fn(year) {
      let year_posts = list.filter(sorted, fn(p) { post_year(p) == year })
      article_section(year, year_posts)
    })

  document_shell(
    PageMeta(
      title: site_name,
      description: site_description,
      path: "/",
      og_type: "website",
      image: None,
      noindex: False,
      json_ld: None,
    ),
    html.div([], [
      hero(),
      html.div([class("space-y-16")], year_sections),
    ]),
  )
}

fn about_page() -> Element(Nil) {
  document_shell(
    PageMeta(
      title: "About | " <> site_name,
      description: "About "
        <> site_name
        <> " — notes and experiments on programming, design, and generative art.",
      path: "/about",
      og_type: "website",
      image: None,
      noindex: False,
      json_ld: None,
    ),
    html.div([], [
      html.header([class("mb-16 max-w-md")], [
        html.h1(
          [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
          [text("About")],
        ),
        html.p(
          [class("text-sm md:text-base leading-relaxed text-neutral-600")],
          [
            text("A brief introduction to this site and myself."),
          ],
        ),
      ]),
      html.div([class("space-y-16")], [
        two_column_section(
          "Profile",
          html.div(
            [
              class(
                "space-y-4 text-sm md:text-base leading-relaxed text-neutral-700",
              ),
            ],
            [
              html.p([], [
                text(
                  "I write notes and experiments on programming, design, and generative art.",
                ),
              ]),
              html.p([], [
                text(
                  "Built with Gleam, Lustre, and Tailwind CSS for a quiet and readable personal web presence.",
                ),
              ]),
            ],
          ),
        ),
        two_column_section(
          "Links",
          html.ul([class("divide-y divide-neutral-200")], [
            link_item("GitHub", "https://github.com/lillian0x"),
            link_item("Codeberg", "https://codeberg.org/lillian0x"),
            link_item("Nostr", "https://nostx.io/lillian@amau.cc"),
          ]),
        ),
      ]),
    ]),
  )
}

fn article_page(p: Post(Nil), all_posts: List(Post(Nil))) -> Element(Nil) {
  let category = post_category(p)
  let category_slug = string.lowercase(category)
  let date_str = format_date(p.date)
  let page_path = "/articles/" <> p.slug
  let description = post_description(p, category)
  let cover_image = dict.get(p.extras, "image") |> option.from_result()
  let #(newer_post, older_post) = adjacent_posts(p, all_posts)

  let schema =
    "{\"@context\":\"https://schema.org\",\"@type\":\"BlogPosting\",\"headline\":\""
    <> json_escape(p.title)
    <> "\",\"description\":\""
    <> json_escape(description)
    <> "\",\"datePublished\":\""
    <> date_str
    <> "\",\"url\":\""
    <> site_url
    <> page_path
    <> "\",\"author\":{\"@type\":\"Person\",\"name\":\""
    <> json_escape(site_name)
    <> "\",\"url\":\""
    <> site_url
    <> "\"}}"

  document_shell(
    PageMeta(
      title: p.title <> " | " <> site_name,
      description: description,
      path: page_path,
      og_type: "article",
      image: cover_image,
      noindex: False,
      json_ld: Some(schema),
    ),
    html.article([], [
      html.header([class("mb-16 max-w-2xl")], [
        back_link("./", "All articles"),
        html.h1(
          [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
          [text(p.title)],
        ),
        html.div([class("flex items-center gap-4 text-xs text-neutral-500")], [
          html.time([attribute.datetime(date_str)], [text(date_str)]),
          html.span([attribute.aria_hidden(True)], [text("·")]),
          html.a(
            [
              attribute.href("categories/" <> category_slug),
              class("hover:text-neutral-900 hover:underline"),
            ],
            [text(category)],
          ),
        ]),
      ]),
      html.div(
        [
          class("border-t border-neutral-200 pt-8 max-w-2xl space-y-6"),
        ],
        p.contents,
      ),
      post_pagination(newer_post, older_post),
    ]),
  )
}

fn post_description(p: Post(Nil), category: String) -> String {
  case dict.get(p.extras, "description") {
    Ok(desc) if desc != "" -> desc
    _ ->
      case dict.get(p.extras, "excerpt") {
        Ok(exc) if exc != "" -> exc
        _ ->
          p.title
          <> " — an article on "
          <> category
          <> " by "
          <> site_name
          <> "."
      }
  }
}

fn json_escape(s: String) -> String {
  s
  |> string.replace("\\", "\\\\")
  |> string.replace("\"", "\\\"")
  |> string.replace("\n", " ")
  |> string.replace("\r", "")
}

fn post_pagination(
  newer: Option(Post(Nil)),
  older: Option(Post(Nil)),
) -> Element(Nil) {
  case newer, older {
    None, None -> element.none()
    _, _ ->
      html.nav(
        [
          attribute.aria_label("Article pagination"),
          class(
            "mt-16 pt-8 border-t border-neutral-200 max-w-2xl grid grid-cols-1 sm:grid-cols-2 gap-6",
          ),
        ],
        [
          case newer {
            Some(np) ->
              html.a(
                [
                  attribute.href("articles/" <> np.slug),
                  class("group flex flex-col gap-1 text-left"),
                ],
                [
                  html.span([class("text-xs text-neutral-500")], [
                    text("← Newer"),
                  ]),
                  html.span(
                    [class("text-sm font-medium group-hover:underline")],
                    [text(np.title)],
                  ),
                ],
              )
            None -> html.div([], [])
          },
          case older {
            Some(op) ->
              html.a(
                [
                  attribute.href("articles/" <> op.slug),
                  class("group flex flex-col gap-1 sm:text-right sm:items-end"),
                ],
                [
                  html.span([class("text-xs text-neutral-500")], [
                    text("Older →"),
                  ]),
                  html.span(
                    [class("text-sm font-medium group-hover:underline")],
                    [text(op.title)],
                  ),
                ],
              )
            None -> html.div([], [])
          },
        ],
      )
  }
}

fn adjacent_posts(
  current: Post(Nil),
  all_posts: List(Post(Nil)),
) -> #(Option(Post(Nil)), Option(Post(Nil))) {
  let sorted = sort_posts(all_posts)
  find_adjacent(sorted, current.slug, None)
}

fn find_adjacent(
  posts: List(Post(Nil)),
  target_slug: String,
  prev: Option(Post(Nil)),
) -> #(Option(Post(Nil)), Option(Post(Nil))) {
  case posts {
    [] -> #(None, None)
    [head, ..tail] ->
      case head.slug == target_slug {
        True -> #(prev, list.first(tail) |> option.from_result())
        False -> find_adjacent(tail, target_slug, Some(head))
      }
  }
}

fn categories_page(posts: List(Post(Nil))) -> Element(Nil) {
  let categories =
    posts
    |> list.map(post_category)
    |> list.unique()

  document_shell(
    PageMeta(
      title: "Categories | " <> site_name,
      description: "Browse all articles by topic on " <> site_name <> ".",
      path: "/categories",
      og_type: "website",
      image: None,
      noindex: False,
      json_ld: None,
    ),
    html.div([], [
      html.header([class("mb-16 max-w-md")], [
        html.h1(
          [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
          [text("Categories")],
        ),
        html.p(
          [class("text-sm md:text-base leading-relaxed text-neutral-600")],
          [
            text("Browse articles by topic."),
          ],
        ),
      ]),
      two_column_section(
        "All Topics",
        html.ul(
          [class("divide-y divide-neutral-200")],
          list.map(categories, fn(cat) {
            let count = list.count(posts, fn(p) { post_category(p) == cat })
            let slug = string.lowercase(cat)

            html.li([class("py-4 flex items-baseline justify-between gap-4")], [
              html.a(
                [
                  attribute.href("categories/" <> slug),
                  class("text-sm md:text-base font-medium hover:underline"),
                ],
                [text(cat)],
              ),
              html.span([class("text-xs text-neutral-500 shrink-0")], [
                text(int.to_string(count) <> " articles"),
              ]),
            ])
          }),
        ),
      ),
    ]),
  )
}

fn category_detail_page(
  category: String,
  posts: List(Post(Nil)),
) -> Element(Nil) {
  let slug = string.lowercase(category)
  let filtered =
    posts
    |> list.filter(fn(p) { string.lowercase(post_category(p)) == slug })
    |> sort_posts()

  document_shell(
    PageMeta(
      title: category <> " | " <> site_name,
      description: "Articles filed under "
        <> category
        <> " on "
        <> site_name
        <> ".",
      path: "/categories/" <> slug,
      og_type: "website",
      image: None,
      noindex: False,
      json_ld: None,
    ),
    html.div([], [
      html.header([class("mb-16 max-w-md")], [
        back_link("categories", "All categories"),
        html.h1(
          [class("text-2xl md:text-3xl font-semibold tracking-tight mb-2")],
          [text(category)],
        ),
        html.p([class("text-sm text-neutral-500")], [
          text(int.to_string(list.length(filtered)) <> " articles"),
        ]),
      ]),
      case filtered {
        [] ->
          html.p(
            [class("border-t border-neutral-200 pt-8 text-sm text-neutral-500")],
            [text("No articles in this category yet.")],
          )
        _ -> two_column_section("Articles", post_list(filtered))
      },
    ]),
  )
}

fn not_found_page() -> Element(Nil) {
  document_shell(
    PageMeta(
      title: "404 Not Found | " <> site_name,
      description: "The requested page could not be found.",
      path: "/404.html",
      og_type: "website",
      image: None,
      noindex: True,
      json_ld: None,
    ),
    html.div([], [
      html.header([class("mb-12 max-w-md")], [
        back_link("./", "Back to home"),
        html.h1([class("text-2xl md:text-3xl font-semibold tracking-tight")], [
          text("404 Not Found"),
        ]),
      ]),
      html.div([class("flex flex-col items-center text-center py-4")], [
        html.figure([class("mb-8")], [
          html.picture([], [
            html.source([
              attribute.srcset("404NotFound.png.generated.avif"),
              attribute.type_("image/avif"),
            ]),
            html.source([
              attribute.srcset("404NotFound.png.generated.webp"),
              attribute.type_("image/webp"),
            ]),
            html.img([
              attribute.src("404NotFound.png"),
              attribute.alt("404 Not Found"),
              attribute.width(448),
              attribute.height(250),
              attribute.attribute("loading", "lazy"),
              attribute.attribute("decoding", "async"),
              class("w-full max-w-md mb-4"),
            ]),
          ]),
          html.figcaption([class("text-xs text-neutral-500")], [
            text("Logo by "),
            external_link(
              "https://github.com/SAWARATSUKI/KawaiiLogos",
              "KawaiiLogos",
              "underline decoration-neutral-300 underline-offset-4 hover:text-neutral-900 hover:decoration-neutral-800",
            ),
          ]),
        ]),
        html.p(
          [
            class(
              "text-sm md:text-base leading-relaxed text-neutral-600 max-w-md",
            ),
          ],
          [
            text(
              "The page you are looking for could not be found. It may have been moved or the URL may be incorrect.",
            ),
          ],
        ),
      ]),
    ]),
  )
}

// --- ヘルパー・UIコンポーネント ---

fn sort_posts(posts: List(Post(Nil))) -> List(Post(Nil)) {
  list.sort(posts, fn(a, b) {
    order.break_tie(
      timestamp.compare(b.date, a.date),
      string.compare(b.slug, a.slug),
    )
  })
}

fn format_date(date: timestamp.Timestamp) -> String {
  date
  |> timestamp.to_rfc3339(calendar.utc_offset)
  |> string.slice(0, 10)
}

fn post_year(p: Post(Nil)) -> String {
  format_date(p.date)
  |> string.slice(0, 4)
}

fn post_category(p: Post(Nil)) -> String {
  dict.get(p.extras, "category")
  |> result.unwrap("Uncategorized")
}

fn post_list(posts: List(Post(Nil))) -> Element(Nil) {
  html.ul(
    [class("divide-y divide-neutral-200")],
    list.map(posts, fn(p) {
      let date_str = format_date(p.date)
      html.li([class("py-4 flex items-baseline justify-between gap-4")], [
        html.a(
          [
            attribute.href("articles/" <> p.slug),
            class("text-sm md:text-base font-medium hover:underline"),
          ],
          [text(p.title)],
        ),
        html.time(
          [
            attribute.datetime(date_str),
            class("text-xs text-neutral-500 shrink-0"),
          ],
          [text(date_str)],
        ),
      ])
    }),
  )
}

fn article_section(year: String, posts: List(Post(Nil))) -> Element(Nil) {
  two_column_section(
    year,
    html.ul(
      [class("divide-y divide-neutral-200")],
      list.map(posts, fn(p) {
        let cat = post_category(p)
        let slug = string.lowercase(cat)
        html.li([class("py-4 flex items-baseline justify-between gap-4")], [
          html.a(
            [
              attribute.href("articles/" <> p.slug),
              class("text-sm md:text-base font-medium hover:underline"),
            ],
            [text(p.title)],
          ),
          html.a(
            [
              attribute.href("categories/" <> slug),
              class("text-xs text-neutral-500 hover:text-neutral-900 shrink-0"),
            ],
            [text(cat)],
          ),
        ])
      }),
    ),
  )
}

fn two_column_section(heading: String, content: Element(Nil)) -> Element(Nil) {
  let heading_id =
    "section-" <> string.lowercase(string.replace(heading, " ", "-"))

  html.section(
    [
      attribute.aria_labelledby(heading_id),
      class("border-t border-neutral-200 pt-8 md:grid md:grid-cols-3 gap-6"),
    ],
    [
      html.h2(
        [
          attribute.id(heading_id),
          class("text-sm font-medium text-neutral-900 mb-4 md:mb-0"),
        ],
        [text(heading)],
      ),
      html.div([class("md:col-span-2")], [content]),
    ],
  )
}

fn hero() -> Element(Nil) {
  html.section([class("mb-20 md:mb-24 max-w-md")], [
    html.h1(
      [
        class(
          "text-2xl md:text-3xl font-semibold tracking-tight text-neutral-900 mb-4",
        ),
      ],
      [text("My corner of the internet")],
    ),
    html.p([class("text-sm md:text-base leading-relaxed text-neutral-600")], [
      text("Welcome to my journal. I write about my journey through "),
      html.a(
        [
          attribute.href("categories/programming"),
          class(
            "underline decoration-neutral-300 underline-offset-4 hover:decoration-neutral-800",
          ),
        ],
        [text("programming")],
      ),
      text(", "),
      html.a(
        [
          attribute.href("categories/design"),
          class(
            "underline decoration-neutral-300 underline-offset-4 hover:decoration-neutral-800",
          ),
        ],
        [text("design")],
      ),
      text(" & "),
      html.a(
        [
          attribute.href("categories/art"),
          class(
            "underline decoration-neutral-300 underline-offset-4 hover:decoration-neutral-800",
          ),
        ],
        [text("generative art")],
      ),
      text("."),
    ]),
  ])
}

fn header(current_path: String) -> Element(Nil) {
  html.header(
    [class("site-header flex items-center justify-between mb-20 md:mb-28")],
    [
      html.a(
        [
          attribute.href("./"),
          ..case current_path == "/" {
            True -> [attribute.aria_current("page")]
            False -> []
          }
        ]
          |> list.append([class("text-xl font-bold tracking-tighter")]),
        [text(site_name)],
      ),
      html.nav([attribute.aria_label("Main navigation")], [
        html.ul([class("flex items-center gap-6 text-sm text-neutral-600")], [
          nav_item("about", "About", current_path == "/about"),
          nav_item(
            "categories",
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
      class("text-neutral-900 font-medium"),
    ]
    False -> [
      attribute.href(href),
      class("hover:text-neutral-900 transition-colors"),
    ]
  }
  html.li([], [html.a(attrs, [text(label)])])
}

fn footer() -> Element(Nil) {
  html.footer(
    [
      class(
        "mt-24 md:mt-32 pt-8 border-t border-neutral-200 flex flex-col sm:flex-row items-start sm:items-end justify-between gap-6 text-xs text-neutral-500 leading-relaxed",
      ),
    ],
    [
      html.div([class("space-y-1 max-w-md")], [
        html.p([], [
          text("Code is licensed under "),
          external_link(
            "https://opensource.org/licenses/MIT",
            "MIT",
            "underline decoration-neutral-300 underline-offset-4 hover:text-neutral-900 hover:decoration-neutral-800",
          ),
          text(". Words and images are licensed under "),
          external_link(
            "https://creativecommons.org/licenses/by-sa/4.0/",
            "CC BY-SA 4.0",
            "underline decoration-neutral-300 underline-offset-4 hover:text-neutral-900 hover:decoration-neutral-800",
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
            html.a(
              [
                attribute.href("feed.xml"),
                class(
                  "underline decoration-neutral-300 underline-offset-4 hover:text-neutral-900 hover:decoration-neutral-800",
                ),
              ],
              [text("RSS")],
            ),
          ]),
          html.li([], [
            external_link(
              "https://github.com/lillian0x",
              "GitHub",
              "underline decoration-neutral-300 underline-offset-4 hover:text-neutral-900 hover:decoration-neutral-800",
            ),
          ]),
          html.li([], [
            external_link(
              "https://codeberg.org/lillian0x",
              "Codeberg",
              "underline decoration-neutral-300 underline-offset-4 hover:text-neutral-900 hover:decoration-neutral-800",
            ),
          ]),
          html.li([], [
            external_link(
              "https://nostx.io/lillian@amau.cc",
              "Nostr",
              "underline decoration-neutral-300 underline-offset-4 hover:text-neutral-900 hover:decoration-neutral-800",
            ),
          ]),
        ]),
      ]),
    ],
  )
}

fn link_item(label: String, link_url: String) -> Element(Nil) {
  html.li([class("py-4 flex items-baseline justify-between gap-4")], [
    external_link(
      link_url,
      label,
      "text-sm md:text-base font-medium hover:underline",
    ),
    html.span([class("text-xs text-neutral-500")], [text(link_url)]),
  ])
}

fn external_link(
  link_url: String,
  label: String,
  class_name: String,
) -> Element(Nil) {
  html.a(
    [
      attribute.href(link_url),
      attribute.target("_blank"),
      attribute.rel("noopener noreferrer"),
      class(class_name),
    ],
    [
      text(label),
      html.span([class("sr-only")], [text(", opens in a new tab")]),
    ],
  )
}

fn back_link(href: String, label: String) -> Element(Nil) {
  html.a(
    [
      attribute.href(href),
      class(
        "inline-flex items-center gap-1.5 mb-6 text-xs text-neutral-500 hover:text-neutral-900",
      ),
    ],
    [
      html.span([attribute.aria_hidden(True)], [text("←")]),
      text(label),
    ],
  )
}
