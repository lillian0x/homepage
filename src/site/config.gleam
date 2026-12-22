import blogatto/config
import blogatto/config/feed/rss
import blogatto/config/post as post_config
import blogatto/config/post/code
import blogatto/config/robots
import blogatto/config/sitemap
import blogatto/post.{type Post}
import gleam/dict.{type Dict}
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import lustre/attribute.{type Attribute}
import lustre/element.{type Element}
import lustre/element/html
import site/layout.{
  ArticlePage, Indexable, NoIndex, PageMeta, StandardPage, document_shell,
  external_link, link_class, site_description, site_name, site_url,
}
import site/post as site_post

pub fn config() -> config.Config(Nil) {
  let articles_config =
    post_config.default()
    |> post_config.path("./content/articles")
    |> post_config.route_prefix("articles")
    |> post_config.syntax_highlighting(code.default())
    |> post_config.h2(fn(attributes, id, children) {
      html.h2([attribute.id(id), ..dict_to_attributes(attributes)], children)
    })
    |> post_config.a(fn(attributes, href, title, children) {
      let title_attributes = case title {
        Some(title_text) -> [attribute.title(title_text)]
        None -> []
      }
      html.a(
        list.flatten([
          [attribute.href(href)],
          title_attributes,
          dict_to_attributes(attributes),
        ]),
        children,
      )
    })
    |> post_config.img(render_responsive_image)
    |> post_config.template(article_page)

  config.new(site_url)
  |> config.output_dir("./dist")
  |> config.static_dir("./assets")
  |> config.post(articles_config)
  |> config.route("/", home_page)
  |> config.route("/about", about_page)
  |> config.route("/categories", categories_page)
  |> config.rss_feed(
    rss.new(site_name, site_url, site_description)
    |> rss.output("feed.xml"),
  )
  |> config.sitemap(sitemap.new("/sitemap.xml"))
  |> config.robots(robots.new(site_url <> "/sitemap.xml"))
}

// ./scripts/optimize-images.sh で事前生成される .generated.avif / .generated.webp を
// <picture> で優先配信し、未対応ブラウザ向けにもとのラスター画像をフォールバックとして残す。
fn render_responsive_image(
  attributes: Dict(String, String),
  source: String,
  alt: String,
  title: Option(String),
) -> Element(Nil) {
  let title_attributes = case title {
    Some(title_text) -> [attribute.title(title_text)]
    None -> []
  }

  let image_tag =
    html.img(
      list.flatten([
        [
          attribute.src(source),
          attribute.alt(alt),
          attribute.attribute("loading", "lazy"),
          attribute.attribute("decoding", "async"),
        ],
        title_attributes,
        dict_to_attributes(attributes),
      ]),
    )

  let lowercase_source = string.lowercase(source)
  let is_raster_image =
    string.ends_with(lowercase_source, ".png")
    || string.ends_with(lowercase_source, ".jpg")
    || string.ends_with(lowercase_source, ".jpeg")

  case is_raster_image {
    True ->
      html.picture([], [
        html.source([
          attribute.srcset(source <> ".generated.avif"),
          attribute.type_("image/avif"),
        ]),
        html.source([
          attribute.srcset(source <> ".generated.webp"),
          attribute.type_("image/webp"),
        ]),
        image_tag,
      ])
    False -> image_tag
  }
}

fn dict_to_attributes(
  attributes: Dict(String, String),
) -> List(Attribute(Nil)) {
  attributes
  |> dict.to_list()
  |> list.map(fn(entry) {
    let #(key, value) = entry
    attribute.attribute(key, value)
  })
}

// --- 各ページ定義 ---

fn home_page(posts: List(Post(Nil))) -> Element(Nil) {
  let grouped_posts = site_post.group_posts_by_year(posts)

  let year_sections =
    list.map(grouped_posts, fn(group) {
      let #(year, year_posts) = group
      article_year_section(year, year_posts)
    })

  document_shell(
    PageMeta(
      title: site_name,
      description: site_description,
      path: "/",
      image: None,
      indexing: Indexable,
      kind: StandardPage,
    ),
    html.div([], [
      hero_section(),
      html.div([attribute.class("space-y-16")], year_sections),
    ]),
  )
}

fn about_page(_posts: List(Post(Nil))) -> Element(Nil) {
  document_shell(
    PageMeta(
      title: "About | " <> site_name,
      description: "About "
        <> site_name
        <> " — notes and experiments on programming, design, and generative art.",
      path: "/about",
      image: None,
      indexing: Indexable,
      kind: StandardPage,
    ),
    html.div([], [
      html.div([attribute.class("mb-16 max-w-md")], [
        html.h1(
          [
            attribute.class(
              "text-2xl md:text-3xl font-semibold tracking-tight mb-3",
            ),
          ],
          [element.text("About")],
        ),
        html.p(
          [
            attribute.class(
              "text-sm md:text-base leading-relaxed text-ink-muted",
            ),
          ],
          [element.text("A brief introduction to this site and myself.")],
        ),
      ]),
      html.div([attribute.class("space-y-16")], [
        two_column_section(
          "Profile",
          html.div(
            [
              attribute.class(
                "space-y-4 text-sm md:text-base leading-relaxed text-ink-body",
              ),
            ],
            [
              html.p([], [
                element.text(
                  "I write notes and experiments on programming, design, and generative art.",
                ),
              ]),
              html.p([], [
                element.text(
                  "Built with Gleam, Lustre, and Tailwind CSS for a quiet and readable personal web presence.",
                ),
              ]),
            ],
          ),
        ),
        two_column_section(
          "Links",
          html.ul([attribute.class("divide-y divide-line")], [
            link_item("GitHub", "https://github.com/lillian0x"),
            link_item("Codeberg", "https://codeberg.org/lillian0x"),
            link_item("Nostr", "https://nostx.io/lillian@amau.cc"),
          ]),
        ),
      ]),
    ]),
  )
}

fn article_page(post: Post(Nil), all_posts: List(Post(Nil))) -> Element(Nil) {
  let category = site_post.post_category(post)
  let category_slug = site_post.heading_to_slug(category)
  let date_string = site_post.format_date(post.date)
  let page_path = "/articles/" <> post.slug
  let description = site_post.post_description(post, category, site_name)
  let #(newer_post, older_post) = site_post.adjacent_posts(post, all_posts)

  let schema =
    "{\"@context\":\"https://schema.org\",\"@type\":\"BlogPosting\",\"headline\":\""
    <> json_escape(post.title)
    <> "\",\"description\":\""
    <> json_escape(description)
    <> "\",\"datePublished\":\""
    <> date_string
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
      title: post.title <> " | " <> site_name,
      description: description,
      path: page_path,
      image: post.featured_image,
      indexing: Indexable,
      kind: ArticlePage(json_ld: schema),
    ),
    html.article([], [
      html.div([attribute.class("mb-16 max-w-2xl")], [
        back_link("/", "All articles"),
        html.h1(
          [
            attribute.class(
              "text-2xl md:text-3xl font-semibold tracking-tight mb-3",
            ),
          ],
          [element.text(post.title)],
        ),
        html.div(
          [attribute.class("flex items-center gap-4 text-xs text-ink-muted")],
          [
            html.time([attribute.datetime(date_string)], [
              element.text(date_string),
            ]),
            html.span([attribute.aria_hidden(True)], [element.text("·")]),
            html.a(
              [
                attribute.href("/categories#" <> category_slug),
                attribute.class("hover:text-ink hover:underline"),
              ],
              [element.text("#" <> category)],
            ),
          ],
        ),
      ]),
      html.div(
        [
          attribute.class(
            "prose-content border-t border-line pt-8 max-w-2xl space-y-6",
          ),
        ],
        post.contents,
      ),
      post_pagination(newer_post, older_post),
    ]),
  )
}

fn categories_page(posts: List(Post(Nil))) -> Element(Nil) {
  let sorted_posts = site_post.sort_posts(posts)
  let categories = site_post.unique_categories(sorted_posts)

  let category_sections =
    list.map(categories, fn(category) {
      let matching_posts =
        list.filter(sorted_posts, fn(post) {
          site_post.post_category(post) == category
        })
      two_column_section("#" <> category, post_list(matching_posts))
    })

  document_shell(
    PageMeta(
      title: "Categories | " <> site_name,
      description: "Browse all articles by topic on " <> site_name <> ".",
      path: "/categories",
      image: None,
      indexing: Indexable,
      kind: StandardPage,
    ),
    html.div([], [
      html.div([attribute.class("mb-16 max-w-md")], [
        html.h1(
          [
            attribute.class(
              "text-2xl md:text-3xl font-semibold tracking-tight mb-3",
            ),
          ],
          [element.text("Categories")],
        ),
        html.p(
          [
            attribute.class(
              "text-sm md:text-base leading-relaxed text-ink-muted",
            ),
          ],
          [element.text("Browse articles by topic.")],
        ),
      ]),
      case category_sections {
        [] ->
          html.p(
            [
              attribute.class(
                "border-t border-line pt-8 text-sm text-ink-muted",
              ),
            ],
            [element.text("No articles yet.")],
          )
        sections -> html.div([attribute.class("space-y-16")], sections)
      },
    ]),
  )
}

pub fn not_found_page() -> Element(Nil) {
  document_shell(
    PageMeta(
      title: "404 Not Found | " <> site_name,
      description: "The requested page could not be found.",
      path: "/404.html",
      image: None,
      indexing: NoIndex,
      kind: StandardPage,
    ),
    html.div([], [
      html.div([attribute.class("mb-12 max-w-md")], [
        back_link("/", "Back to home"),
        html.h1(
          [attribute.class("text-2xl md:text-3xl font-semibold tracking-tight")],
          [element.text("404 Not Found")],
        ),
      ]),
      html.div(
        [attribute.class("flex flex-col items-center text-center py-4")],
        [
          html.figure([attribute.class("mb-8")], [
            html.picture([], [
              html.source([
                attribute.srcset("/404NotFound.png.generated.avif"),
                attribute.type_("image/avif"),
              ]),
              html.source([
                attribute.srcset("/404NotFound.png.generated.webp"),
                attribute.type_("image/webp"),
              ]),
              html.img([
                attribute.src("/404NotFound.png"),
                attribute.alt("404 Not Found"),
                attribute.width(448),
                attribute.height(250),
                attribute.attribute("loading", "lazy"),
                attribute.attribute("decoding", "async"),
                attribute.class("w-full max-w-md mb-4"),
              ]),
            ]),
            html.figcaption([attribute.class("text-xs text-ink-muted")], [
              element.text("Logo by "),
              external_link(
                "https://github.com/SAWARATSUKI/KawaiiLogos",
                "KawaiiLogos",
                link_class,
              ),
            ]),
          ]),
          html.p(
            [
              attribute.class(
                "text-sm md:text-base leading-relaxed text-ink-muted max-w-md",
              ),
              attribute.lang("en"),
            ],
            [
              element.text(
                "The page you are looking for could not be found. It may have been moved or the URL may be incorrect.",
              ),
            ],
          ),
        ],
      ),
    ]),
  )
}

fn json_escape(value: String) -> String {
  value
  |> string.replace("\\", "\\\\")
  |> string.replace("\"", "\\\"")
  |> string.replace("\n", " ")
  |> string.replace("\r", "")
}

// --- ページ内 UI パーツ（このモジュール内部でのみ使用） ---

fn hero_section() -> Element(Nil) {
  html.section([attribute.class("mb-20 md:mb-24 max-w-md")], [
    html.h1(
      [
        attribute.class(
          "text-2xl md:text-3xl font-semibold tracking-tight text-ink mb-4",
        ),
      ],
      [element.text("My corner of the internet")],
    ),
    html.p(
      [attribute.class("text-sm md:text-base leading-relaxed text-ink-muted")],
      [
        element.text("Welcome to my journal. I write about my journey through "),
        html.a(
          [
            attribute.href("/categories#programming"),
            attribute.class(link_class),
          ],
          [element.text("programming")],
        ),
        element.text(", "),
        html.a(
          [attribute.href("/categories#design"), attribute.class(link_class)],
          [element.text("design")],
        ),
        element.text(" & "),
        html.a(
          [attribute.href("/categories#art"), attribute.class(link_class)],
          [element.text("generative art")],
        ),
        element.text("."),
      ],
    ),
  ])
}

fn two_column_section(heading: String, content: Element(Nil)) -> Element(Nil) {
  let heading_id = site_post.heading_to_slug(heading)

  html.section(
    [
      attribute.aria_labelledby(heading_id),
      attribute.class(
        "scroll-mt-16 border-t border-line pt-8 md:grid md:grid-cols-3 gap-6",
      ),
    ],
    [
      html.h2(
        [
          attribute.id(heading_id),
          attribute.class("text-sm font-medium text-ink mb-4 md:mb-0"),
        ],
        [element.text(heading)],
      ),
      html.div([attribute.class("md:col-span-2")], [content]),
    ],
  )
}

fn post_list(posts: List(Post(Nil))) -> Element(Nil) {
  html.ul(
    [attribute.class("divide-y divide-line")],
    list.map(posts, fn(post) {
      let date_string = site_post.format_date(post.date)
      html.li(
        [attribute.class("py-4 flex items-baseline justify-between gap-4")],
        [
          html.a(
            [
              attribute.href("/articles/" <> post.slug),
              attribute.class(
                "text-sm md:text-base font-medium hover:underline",
              ),
            ],
            [element.text(post.title)],
          ),
          html.time(
            [
              attribute.datetime(date_string),
              attribute.class("text-xs text-ink-muted shrink-0"),
            ],
            [element.text(date_string)],
          ),
        ],
      )
    }),
  )
}

fn article_year_section(year: String, posts: List(Post(Nil))) -> Element(Nil) {
  two_column_section(
    year,
    html.ul(
      [attribute.class("divide-y divide-line")],
      list.map(posts, fn(post) {
        let category = site_post.post_category(post)
        let slug = site_post.heading_to_slug(category)
        html.li(
          [attribute.class("py-4 flex items-baseline justify-between gap-4")],
          [
            html.a(
              [
                attribute.href("/articles/" <> post.slug),
                attribute.class(
                  "text-sm md:text-base font-medium hover:underline",
                ),
              ],
              [element.text(post.title)],
            ),
            html.a(
              [
                attribute.href("/categories#" <> slug),
                attribute.class(
                  "text-xs text-ink-muted hover:text-ink shrink-0",
                ),
              ],
              [element.text("#" <> category)],
            ),
          ],
        )
      }),
    ),
  )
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
          attribute.class(
            "mt-16 pt-8 border-t border-line max-w-2xl grid grid-cols-1 sm:grid-cols-2 gap-6",
          ),
        ],
        [
          case newer {
            Some(newer_post) ->
              html.a(
                [
                  attribute.href("/articles/" <> newer_post.slug),
                  attribute.rel("next"),
                  attribute.class("group flex flex-col gap-1 text-left"),
                ],
                [
                  html.span([attribute.class("text-xs text-ink-muted")], [
                    html.span([attribute.aria_hidden(True)], [
                      element.text("← "),
                    ]),
                    element.text("Newer"),
                    html.span([attribute.class("sr-only")], [
                      element.text(" article: "),
                    ]),
                  ]),
                  html.span(
                    [
                      attribute.class(
                        "text-sm font-medium group-hover:underline",
                      ),
                    ],
                    [element.text(newer_post.title)],
                  ),
                ],
              )
            None -> element.none()
          },
          case older {
            Some(older_post) ->
              html.a(
                [
                  attribute.href("/articles/" <> older_post.slug),
                  attribute.rel("prev"),
                  attribute.class(
                    "group flex flex-col gap-1 sm:col-start-2 sm:text-right sm:items-end",
                  ),
                ],
                [
                  html.span([attribute.class("text-xs text-ink-muted")], [
                    element.text("Older"),
                    html.span([attribute.class("sr-only")], [
                      element.text(" article: "),
                    ]),
                    html.span([attribute.aria_hidden(True)], [
                      element.text(" →"),
                    ]),
                  ]),
                  html.span(
                    [
                      attribute.class(
                        "text-sm font-medium group-hover:underline",
                      ),
                    ],
                    [element.text(older_post.title)],
                  ),
                ],
              )
            None -> element.none()
          },
        ],
      )
  }
}

fn link_item(label: String, link_url: String) -> Element(Nil) {
  html.li([attribute.class("py-4 flex items-baseline justify-between gap-4")], [
    external_link(
      link_url,
      label,
      "text-sm md:text-base font-medium hover:underline",
    ),
    html.span([attribute.class("text-xs text-ink-muted")], [
      element.text(link_url),
    ]),
  ])
}

fn back_link(href: String, label: String) -> Element(Nil) {
  html.a(
    [
      attribute.href(href),
      attribute.class(
        "inline-flex items-center gap-1.5 mb-6 text-xs text-ink-muted hover:text-ink",
      ),
    ],
    [
      html.span([attribute.aria_hidden(True)], [element.text("←")]),
      element.text(label),
    ],
  )
}
