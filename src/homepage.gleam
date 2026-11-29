import gleam/int
import gleam/list
import gleam/uri.{type Uri}
import lustre
import lustre/attribute.{class}
import lustre/effect.{type Effect}
import lustre/element.{type Element, text}
import lustre/element/html
import modem

@external(javascript, "./transition_ffi.mjs", "run_transition")
fn run_transition(callback: fn() -> Nil) -> Nil

type Route {
  Home
  About
  ArticleDetail(id: Int)
  NotFound
}

type Article {
  Article(id: Int, title: String, published_at: String, body: String)
}

type Model {
  Model(route: Route, articles: List(Article))
}

fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  let initial_route = case modem.initial_uri() {
    Ok(uri) -> parse_route(uri)
    Error(_) -> Home
  }

  let articles = [
    Article(1, "最初の記事", "2025-12-09", "記事1の本文です。"),
    Article(2, "2つ目の記事", "2026-11-08", "記事2の本文です。"),
  ]

  #(
    Model(route: initial_route, articles: articles),
    modem.init(fn(uri) { UrlChanged(parse_route(uri)) }),
  )
}

fn parse_route(uri: Uri) -> Route {
  case uri.path_segments(uri.path) {
    [] -> Home
    ["about"] -> About
    ["articles", id_str] ->
      case int.parse(id_str) {
        Ok(id) -> ArticleDetail(id)
        Error(_) -> NotFound
      }
    _ -> NotFound
  }
}

type Msg {
  UrlChanged(Route)
  TransitionReady(Route)
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UrlChanged(next_route) -> #(
      model,
      effect.from(fn(dispatch) {
        run_transition(fn() { dispatch(TransitionReady(next_route)) })
      }),
    )

    TransitionReady(next_route) -> #(
      Model(..model, route: next_route),
      effect.none(),
    )
  }
}

fn view(model: Model) -> Element(Msg) {
  html.div([class("px-4")], [
    header(),
    case model.route {
      Home -> home(model.articles)
      About -> about()
      ArticleDetail(id) -> article(model.articles, id)
      NotFound -> not_found()
    },
    footer(),
  ])
}

fn home(articles: List(Article)) -> Element(Msg) {
  html.main([class("px-4")], [
    html.h1([class("text-2xl mb-2")], [text("記事一覧")]),
    html.ul(
      [],
      list.map(articles, fn(a) {
        html.li([class("py-2")], [
          html.a([attribute.href("/articles/" <> int.to_string(a.id))], [
            text(a.title),
          ]),
          html.time(
            [
              attribute.datetime(a.published_at),
              class("ml-2 text-xs font-mono text-gray-500 shrink-0"),
            ],
            [text(a.published_at)],
          ),
        ])
      }),
    ),
  ])
}

fn about() -> Element(Msg) {
  html.main([class("px-4")], [
    html.h1([class("text-2xl mb-2")], [text("About Me")]),
    html.p([], [text("自己紹介ページです。")]),
  ])
}

fn article(articles: List(Article), id: Int) -> Element(Msg) {
  case list.find(articles, fn(a) { a.id == id }) {
    Ok(a) ->
      html.main([class("px-4")], [
        html.h1([class("text-2xl")], [text(a.title)]),
        html.p([class("text-xs font-mono text-gray-500 mb-2")], [
          text("公開日: "),
          html.time([attribute.datetime(a.published_at)], [
            text(a.published_at),
          ]),
        ]),
        html.p([], [text(a.body)]),
        html.p([class("mt-2")], [
          html.a([attribute.href("/"), class("hover:underline")], [text("戻る")]),
        ]),
      ])
    Error(_) -> html.p([], [text("記事が見つかりません")])
  }
}

fn not_found() -> Element(msg) {
  html.p([class("text-center")], [
    html.img([attribute.src("/404 NotFound.png"), attribute.alt("404 NotFound")]),
    html.a(
      [
        attribute.href("https://github.com/SAWARATSUKI/KawaiiLogos"),
        attribute.target("_blank"),
        attribute.rel("noopener"),
        class("text-yellow-500 hover:underline"),
      ],
      [text("KawaiiLogos")],
    ),
  ])
}

fn header() -> Element(msg) {
  html.header([class("mb-2 py-2 border-b border-gray-400")], [
    html.nav([attribute.aria_label("main navigation")], [
      html.ul([class("flex items-center divide-x divide-gray-400 text-sm")], [
        html.li([class("px-3")], [
          html.a(
            [
              attribute.href("/"),
              class("text-blue-700 hover:underline"),
            ],
            [text("Home")],
          ),
        ]),
        html.li([class("px-3")], [
          html.a(
            [
              attribute.href("/about"),
              class("text-blue-700 hover:underline"),
            ],
            [text("About")],
          ),
        ]),
      ]),
    ]),
  ])
}

fn footer() -> Element(msg) {
  html.footer([class("border-t border-gray-400 mt-2")], [
    html.div([class("px-2 text-center")], [
      html.p([], [
        html.small([], [
          text("Code is licensed under "),
          html.a(
            [
              attribute.href("https://opensource.org/licenses/MIT"),
              attribute.target("_blank"),
              attribute.rel("noopener"),
              class("text-blue-500 hover:underline"),
            ],
            [text("MIT")],
          ),
          text(". "),
          text("Words and images are licensed under "),
          html.a(
            [
              attribute.href("https://creativecommons.org/licenses/by-sa/4.0/"),
              attribute.target("_blank"),
              attribute.rel("noopener"),
              class("text-blue-500 hover:underline"),
            ],
            [text("CC BY-SA 4.0")],
          ),
          text(". "),
          text(
            "Quoted images remain the copyright of their respecitive authors.",
          ),
        ]),
      ]),
      html.p([], [
        html.small([], [text("\u{00A9} 2026 lillian")]),
      ]),
    ]),
    html.ul([class("flex justify-center item-center gap-4")], [
      html.li([], [
        html.a(
          [
            attribute.href("https://github.com/lillian0x"),
            attribute.target("_blank"),
            class("hover:underline"),
          ],
          [text("GitHub")],
        ),
      ]),
      html.li([], [
        html.a(
          [
            attribute.href("https://Codeberg.org/lillian0x"),
            attribute.target("_blank"),
            class("hover:underline"),
          ],
          [text("Codeberg")],
        ),
      ]),
      html.li([], [
        html.a(
          [
            attribute.href("https://nostx.io/lillian@amau.cc"),
            attribute.target("_blank"),
            class("hover:underline"),
          ],
          [text("Nostr")],
        ),
      ]),
    ]),
  ])
}

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
