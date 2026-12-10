import blogatto/config
import blogatto/config/feed/rss
import blogatto/config/post as post_config
import blogatto/config/post/code
import blogatto/config/robots
import blogatto/config/sitemap
import blogatto/post.{type Post}
import gleam/dict
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import lustre/attribute.{class}
import lustre/element.{type Element, text}
import lustre/element/html
import site/components.{
  article_section, back_link, external_link, hero, link_class, link_item,
  post_list, post_pagination, two_column_section,
}
import site/layout.{
  PageMeta, document_shell, site_description, site_name, site_url,
}
import site/post as site_post

const known_categories = ["Programming", "Design", "Art"]

pub fn config() -> config.Config(Nil) {
  let articles_cfg =
    post_config.default()
    |> post_config.path("./content/articles")
    |> post_config.route_prefix("articles")
    |> post_config.syntax_highlighting(code.default())
    |> post_config.h2(fn(attrs, id, children) {
      html.h2([attribute.id(id), ..dict_to_attrs(attrs)], children)
    })
    |> post_config.a(fn(attrs, href, title, children) {
      let title_attrs = case title {
        Some(t) -> [attribute.title(t)]
        None -> []
      }
      html.a(
        list.flatten([
          [attribute.href(href)],
          title_attrs,
          dict_to_attrs(attrs),
        ]),
        children,
      )
    })
    |> post_config.img(fn(attrs, src, alt, title) {
      let title_attrs = case title {
        Some(t) -> [attribute.title(t)]
        None -> []
      }

      let img_tag =
        html.img(
          list.flatten([
            [
              attribute.src(src),
              attribute.alt(alt),
              attribute.attribute("loading", "lazy"),
              attribute.attribute("decoding", "async"),
            ],
            title_attrs,
            dict_to_attrs(attrs),
          ]),
        )

      let lower = string.lowercase(src)
      case
        string.ends_with(lower, ".png")
        || string.ends_with(lower, ".jpg")
        || string.ends_with(lower, ".jpeg")
      {
        True ->
          html.picture([], [
            html.source([
              attribute.srcset(src <> ".generated.avif"),
              attribute.type_("image/avif"),
            ]),
            html.source([
              attribute.srcset(src <> ".generated.webp"),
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

fn home_page(posts: List(Post(Nil))) -> Element(Nil) {
  let sorted = site_post.sort_posts(posts)

  let years =
    sorted
    |> list.map(site_post.post_year)
    |> list.unique()

  let year_sections =
    list.map(years, fn(year) {
      let year_posts =
        list.filter(sorted, fn(p) { site_post.post_year(p) == year })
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
      html.div([class("mb-16 max-w-md")], [
        html.h1(
          [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
          [text("About")],
        ),
        html.p([class("text-sm md:text-base leading-relaxed text-ink-muted")], [
          text("A brief introduction to this site and myself."),
        ]),
      ]),
      html.div([class("space-y-16")], [
        two_column_section(
          "Profile",
          html.div(
            [
              class(
                "space-y-4 text-sm md:text-base leading-relaxed text-ink-body",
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
          html.ul([class("divide-y divide-line")], [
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
  let category = site_post.post_category(p)
  let category_slug = string.lowercase(category)
  let date_str = site_post.format_date(p.date)
  let page_path = "/articles/" <> p.slug
  let description = site_post.post_description(p, category, site_name)
  let cover_image = p.featured_image
  let #(newer_post, older_post) = site_post.adjacent_posts(p, all_posts)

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
      html.div([class("mb-16 max-w-2xl")], [
        back_link("/", "All articles"),
        html.h1(
          [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
          [text(p.title)],
        ),
        html.div([class("flex items-center gap-4 text-xs text-ink-muted")], [
          html.time([attribute.datetime(date_str)], [text(date_str)]),
          html.span([attribute.aria_hidden(True)], [text("·")]),
          html.a(
            [
              attribute.href("/categories/" <> category_slug),
              class("hover:text-ink hover:underline"),
            ],
            [text(category)],
          ),
        ]),
      ]),
      html.div(
        [
          class("prose-content border-t border-line pt-8 max-w-2xl space-y-6"),
        ],
        p.contents,
      ),
      post_pagination(newer_post, older_post),
    ]),
  )
}

fn categories_page(posts: List(Post(Nil))) -> Element(Nil) {
  let categories =
    posts
    |> list.map(site_post.post_category)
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
      html.div([class("mb-16 max-w-md")], [
        html.h1(
          [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
          [text("Categories")],
        ),
        html.p([class("text-sm md:text-base leading-relaxed text-ink-muted")], [
          text("Browse articles by topic."),
        ]),
      ]),
      two_column_section(
        "All Topics",
        html.ul(
          [class("divide-y divide-line")],
          list.map(categories, fn(cat) {
            let count =
              list.count(posts, fn(p) { site_post.post_category(p) == cat })
            let slug = string.lowercase(cat)

            html.li([class("py-4 flex items-baseline justify-between gap-4")], [
              html.a(
                [
                  attribute.href("/categories/" <> slug),
                  class("text-sm md:text-base font-medium hover:underline"),
                ],
                [text(cat)],
              ),
              html.span([class("text-xs text-ink-muted shrink-0")], [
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
    |> list.filter(fn(p) {
      string.lowercase(site_post.post_category(p)) == slug
    })
    |> site_post.sort_posts()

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
      html.div([class("mb-16 max-w-md")], [
        back_link("/categories", "All categories"),
        html.h1(
          [class("text-2xl md:text-3xl font-semibold tracking-tight mb-2")],
          [text(category)],
        ),
        html.p([class("text-sm text-ink-muted")], [
          text(int.to_string(list.length(filtered)) <> " articles"),
        ]),
      ]),
      case filtered {
        [] ->
          html.p([class("border-t border-line pt-8 text-sm text-ink-muted")], [
            text("No articles in this category yet."),
          ])
        _ -> two_column_section("Articles", post_list(filtered))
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
      og_type: "website",
      image: None,
      noindex: True,
      json_ld: None,
    ),
    html.div([], [
      html.div([class("mb-12 max-w-md")], [
        back_link("/", "Back to home"),
        html.h1([class("text-2xl md:text-3xl font-semibold tracking-tight")], [
          text("404 Not Found"),
        ]),
      ]),
      html.div([class("flex flex-col items-center text-center py-4")], [
        html.figure([class("mb-8")], [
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
              class("w-full max-w-md mb-4"),
            ]),
          ]),
          html.figcaption([class("text-xs text-ink-muted")], [
            text("Logo by "),
            external_link(
              "https://github.com/SAWARATSUKI/KawaiiLogos",
              "KawaiiLogos",
              link_class,
            ),
          ]),
        ]),
        html.p(
          [
            class(
              "text-sm md:text-base leading-relaxed text-ink-muted max-w-md",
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

fn json_escape(s: String) -> String {
  s
  |> string.replace("\\", "\\\\")
  |> string.replace("\"", "\\\"")
  |> string.replace("\n", " ")
  |> string.replace("\r", "")
}
