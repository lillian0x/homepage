import blogatto/post.{type Post}
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import lustre/attribute.{class}
import lustre/element.{type Element, text}
import lustre/element/html
import site/post as site_post

pub const link_class =
  "underline decoration-line-strong underline-offset-4 hover:text-ink hover:decoration-ink"

pub fn hero() -> Element(Nil) {
  html.section([class("mb-20 md:mb-24 max-w-md")], [
    html.h1(
      [
        class("text-2xl md:text-3xl font-semibold tracking-tight text-ink mb-4"),
      ],
      [text("My corner of the internet")],
    ),
    html.p([class("text-sm md:text-base leading-relaxed text-ink-muted")], [
      text("Welcome to my journal. I write about my journey through "),
      html.a([attribute.href("/categories/programming"), class(link_class)], [
        text("programming"),
      ]),
      text(", "),
      html.a([attribute.href("/categories/design"), class(link_class)], [
        text("design"),
      ]),
      text(" & "),
      html.a([attribute.href("/categories/art"), class(link_class)], [
        text("generative art"),
      ]),
      text("."),
    ]),
  ])
}

pub fn two_column_section(
  heading: String,
  content: Element(Nil),
) -> Element(Nil) {
  let heading_id =
    "section-" <> string.lowercase(string.replace(heading, " ", "-"))

  html.section(
    [
      attribute.aria_labelledby(heading_id),
      class("border-t border-line pt-8 md:grid md:grid-cols-3 gap-6"),
    ],
    [
      html.h2(
        [
          attribute.id(heading_id),
          class("text-sm font-medium text-ink mb-4 md:mb-0"),
        ],
        [text(heading)],
      ),
      html.div([class("md:col-span-2")], [content]),
    ],
  )
}

pub fn post_list(posts: List(Post(Nil))) -> Element(Nil) {
  html.ul(
    [class("divide-y divide-line")],
    list.map(posts, fn(p) {
      let date_str = site_post.format_date(p.date)
      html.li([class("py-4 flex items-baseline justify-between gap-4")], [
        html.a(
          [
            attribute.href("/articles/" <> p.slug),
            class("text-sm md:text-base font-medium hover:underline"),
          ],
          [text(p.title)],
        ),
        html.time(
          [
            attribute.datetime(date_str),
            class("text-xs text-ink-muted shrink-0"),
          ],
          [text(date_str)],
        ),
      ])
    }),
  )
}

pub fn article_section(year: String, posts: List(Post(Nil))) -> Element(Nil) {
  two_column_section(
    year,
    html.ul(
      [class("divide-y divide-line")],
      list.map(posts, fn(p) {
        let cat = site_post.post_category(p)
        let slug = string.lowercase(cat)
        html.li([class("py-4 flex items-baseline justify-between gap-4")], [
          html.a(
            [
              attribute.href("/articles/" <> p.slug),
              class("text-sm md:text-base font-medium hover:underline"),
            ],
            [text(p.title)],
          ),
          html.a(
            [
              attribute.href("/categories/" <> slug),
              class("text-xs text-ink-muted hover:text-ink shrink-0"),
            ],
            [text(cat)],
          ),
        ])
      }),
    ),
  )
}

pub fn post_pagination(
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
            "mt-16 pt-8 border-t border-line max-w-2xl grid grid-cols-1 sm:grid-cols-2 gap-6",
          ),
        ],
        [
          case newer {
            Some(np) ->
              html.a(
                [
                  attribute.href("/articles/" <> np.slug),
                  attribute.rel("next"),
                  class("group flex flex-col gap-1 text-left"),
                ],
                [
                  html.span([class("text-xs text-ink-muted")], [
                    html.span([attribute.aria_hidden(True)], [text("← ")]),
                    text("Newer"),
                    html.span([class("sr-only")], [text(" article: ")]),
                  ]),
                  html.span(
                    [class("text-sm font-medium group-hover:underline")],
                    [text(np.title)],
                  ),
                ],
              )
            None -> element.none()
          },
          case older {
            Some(op) ->
              html.a(
                [
                  attribute.href("/articles/" <> op.slug),
                  attribute.rel("prev"),
                  class(
                    "group flex flex-col gap-1 sm:col-start-2 sm:text-right sm:items-end",
                  ),
                ],
                [
                  html.span([class("text-xs text-ink-muted")], [
                    text("Older"),
                    html.span([class("sr-only")], [text(" article: ")]),
                    html.span([attribute.aria_hidden(True)], [text(" →")]),
                  ]),
                  html.span(
                    [class("text-sm font-medium group-hover:underline")],
                    [text(op.title)],
                  ),
                ],
              )
            None -> element.none()
          },
        ],
      )
  }
}

pub fn link_item(label: String, link_url: String) -> Element(Nil) {
  html.li([class("py-4 flex items-baseline justify-between gap-4")], [
    external_link(
      link_url,
      label,
      "text-sm md:text-base font-medium hover:underline",
    ),
    html.span([class("text-xs text-ink-muted")], [text(link_url)]),
  ])
}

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
      class(class_name),
    ],
    [
      text(label),
      html.span([class("sr-only")], [text(", opens in a new tab")]),
    ],
  )
}

pub fn back_link(href: String, label: String) -> Element(Nil) {
  html.a(
    [
      attribute.href(href),
      class(
        "inline-flex items-center gap-1.5 mb-6 text-xs text-ink-muted hover:text-ink",
      ),
    ],
    [
      html.span([attribute.aria_hidden(True)], [text("←")]),
      text(label),
    ],
  )
}
