import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/string
import gleam/uri.{type Uri}
import lustre
import lustre/attribute.{class}
import lustre/effect.{type Effect}
import lustre/element.{type Element, text}
import lustre/element/html
import modem

@external(javascript, "./transition_ffi.mjs", "run_transition")
fn run_transition(callback: fn() -> Nil) -> Nil

@external(javascript, "./http_ffi.mjs", "do_fetch_json")
fn do_fetch_json(
  url: String,
  on_success: fn(Dynamic) -> Nil,
  on_error: fn(String) -> Nil,
) -> Nil

@external(javascript, "./http_ffi.mjs", "schedule_idle_prefetch")
fn schedule_idle_prefetch(callback: fn() -> Nil) -> Nil

@external(javascript, "./dom_ffi.mjs", "handle_scroll_on_navigation")
fn handle_scroll_on_navigation() -> Nil

@external(javascript, "./dom_ffi.mjs", "set_title")
fn set_title(title: String) -> Nil

type RemoteData(a) {
  Loading
  Loaded(a)
  Failed(String)
}

type Route {
  Home
  About
  Categories
  CategoryDetail(slug: String)
  ArticleDetail(id: Int)
  NotFound
}

type ContentBlock {
  Paragraph(text: String)
  Heading(text: String)
  CodeBlock(lang: String, code: String)
}

type Article {
  Article(
    id: Int,
    title: String,
    category: String,
    published_at: String,
    body: Option(List(ContentBlock)),
  )
}

type Model {
  Model(route: Route, articles: RemoteData(List(Article)), all_prefetched: Bool)
}

type Msg {
  UrlChanged(Route)
  TransitionReady(Route)
  InitialDataFetched(Result(List(Article), String))
  SingleArticleFetched(Result(Article, String))
  AllArticlesPrefetched(Result(List(Article), String))
}

fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  let initial_route = case modem.initial_uri() {
    Ok(uri) -> parse_route(uri)
    Error(_) -> Home
  }

  let #(initial_articles, initial_fetch_effect) = case initial_route {
    ArticleDetail(id) -> #(Loading, fetch_single_article(id))
    Home | Categories | CategoryDetail(_) | About | NotFound -> #(
      Loading,
      fetch_index(),
    )
  }

  #(
    Model(
      route: initial_route,
      articles: initial_articles,
      all_prefetched: False,
    ),
    effect.batch([
      modem.init(fn(uri) { UrlChanged(parse_route(uri)) }),
      initial_fetch_effect,
      update_title_effect(initial_route, initial_articles),
    ]),
  )
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UrlChanged(next_route) -> #(
      model,
      effect.from(fn(dispatch) {
        run_transition(fn() { dispatch(TransitionReady(next_route)) })
      }),
    )

    TransitionReady(next_route) -> {
      // 遷移先が記事詳細で、まだ本文(body)が手元にない場合は個別JSONを取得（Save-Data等で未プリフェッチ時のフォールバック）
      let on_demand_effect = case next_route, model.articles {
        ArticleDetail(id), Loaded(articles) ->
          case list.find(articles, fn(a) { a.id == id }) {
            Ok(Article(body: Some(_), ..)) -> effect.none()
            _ -> fetch_single_article(id)
          }
        _, _ -> effect.none()
      }

      #(
        Model(..model, route: next_route),
        effect.batch([
          effect.from(fn(_) { handle_scroll_on_navigation() }),
          update_title_effect(next_route, model.articles),
          on_demand_effect,
        ]),
      )
    }

    // 1段階目完了（index.json または 単体記事）：描画確定後、アイドル時プリフェッチを予約
    InitialDataFetched(Ok(articles)) -> {
      let next_articles = Loaded(articles)
      let idle_effect = case model.all_prefetched {
        True -> effect.none()
        False -> prefetch_all_in_idle()
      }
      #(
        Model(..model, articles: next_articles),
        effect.batch([
          update_title_effect(model.route, next_articles),
          idle_effect,
        ]),
      )
    }

    InitialDataFetched(Error(reason)) -> #(
      Model(..model, articles: Failed(reason)),
      effect.none(),
    )

    // 単体記事取得完了：既存リストがあればマージし、なければ1件リストとして保持
    SingleArticleFetched(Ok(fetched)) -> {
      let merged = case model.articles {
        Loaded(existing) ->
          case list.any(existing, fn(a) { a.id == fetched.id }) {
            True ->
              list.map(existing, fn(a) {
                case a.id == fetched.id {
                  True -> fetched
                  False -> a
                }
              })
            False -> [fetched, ..existing]
          }
        _ -> [fetched]
      }
      let next_articles = Loaded(merged)
      let idle_effect = case model.all_prefetched {
        True -> effect.none()
        False -> prefetch_all_in_idle()
      }
      #(
        Model(..model, articles: next_articles),
        effect.batch([
          update_title_effect(model.route, next_articles),
          idle_effect,
        ]),
      )
    }

    SingleArticleFetched(Error(reason)) ->
      case model.articles {
        // すでに一覧データがある場合は一覧を壊さずそのままにする
        Loaded(_) -> #(model, effect.none())
        // 初回 /articles/:id 直アクセスで単体JSON取得が失敗した場合、
        // index.json 取得へフォールバックしてアプリ全体が止まるのを防ぐ
        _ -> #(Model(..model, articles: Failed(reason)), fetch_index())
      }
    // 2段階目完了（all.json）：完全版リストへ静かに差し替え
    AllArticlesPrefetched(Ok(all_articles)) -> {
      let next_articles = Loaded(all_articles)
      #(
        Model(..model, articles: next_articles, all_prefetched: True),
        update_title_effect(model.route, next_articles),
      )
    }

    // バックグラウンドプリフェッチの失敗はUIエラーにせず静かに無視
    AllArticlesPrefetched(Error(_)) -> #(model, effect.none())
  }
}

fn content_block_decoder() -> decode.Decoder(ContentBlock) {
  use block_type <- decode.field("type", decode.string)
  case block_type {
    "paragraph" -> {
      use text <- decode.field("text", decode.string)
      decode.success(Paragraph(text:))
    }
    "heading" -> {
      use text <- decode.field("text", decode.string)
      decode.success(Heading(text:))
    }
    "code" -> {
      use lang <- decode.optional_field("lang", "", decode.string)
      use code <- decode.field("code", decode.string)
      decode.success(CodeBlock(lang:, code:))
    }
    _ -> decode.failure(Paragraph(""), "ContentBlock")
  }
}

fn article_decoder() -> decode.Decoder(Article) {
  use id <- decode.field("id", decode.int)
  use title <- decode.field("title", decode.string)
  use category <- decode.field("category", decode.string)
  use published_at <- decode.field("published_at", decode.string)
  // body フィールドが無い（index.json）場合は None、ある場合は Some(List(ContentBlock))
  use body <- decode.optional_field(
    "body",
    None,
    decode.optional(decode.list(content_block_decoder())),
  )
  decode.success(Article(id:, title:, category:, published_at:, body:))
}

fn fetch_index() -> Effect(Msg) {
  effect.from(fn(dispatch) {
    do_fetch_json(
      "/data/index.json",
      fn(raw) {
        case decode.run(raw, decode.list(article_decoder())) {
          Ok(articles) -> dispatch(InitialDataFetched(Ok(articles)))
          Error(errs) ->
            dispatch(
              InitialDataFetched(Error("Decode error: " <> string.inspect(errs))),
            )
        }
      },
      fn(err) { dispatch(InitialDataFetched(Error(err))) },
    )
  })
}

fn fetch_single_article(id: Int) -> Effect(Msg) {
  effect.from(fn(dispatch) {
    do_fetch_json(
      "/data/articles/" <> int.to_string(id) <> ".json",
      fn(raw) {
        case decode.run(raw, decode.list(article_decoder())) {
          Ok(articles) -> dispatch(InitialDataFetched(Ok(articles)))
          Error(errs) ->
            dispatch(
              InitialDataFetched(Error("Decode error: " <> string.inspect(errs))),
            )
        }
      },
      fn(err) { dispatch(SingleArticleFetched(Error(err))) },
    )
  })
}

fn prefetch_all_in_idle() -> Effect(Msg) {
  effect.from(fn(dispatch) {
    schedule_idle_prefetch(fn() {
      do_fetch_json(
        "/data/all.json",
        fn(raw) {
          case decode.run(raw, decode.list(article_decoder())) {
            Ok(articles) -> dispatch(AllArticlesPrefetched(Ok(articles)))
            Error(_) -> dispatch(AllArticlesPrefetched(Error("Decode error")))
          }
        },
        fn(err) { dispatch(AllArticlesPrefetched(Error(err))) },
      )
    })
  })
}

fn parse_route(uri: Uri) -> Route {
  case uri.path_segments(uri.path) {
    [] -> Home
    ["about"] -> About
    ["categories"] -> Categories
    ["categories", slug] -> CategoryDetail(slug)
    ["articles", id_str] ->
      case int.parse(id_str) {
        Ok(id) -> ArticleDetail(id)
        Error(_) -> NotFound
      }
    _ -> NotFound
  }
}

fn page_title(
  route: Route,
  articles_state: RemoteData(List(Article)),
) -> String {
  let site_name = "lillian"

  case route {
    Home -> site_name
    About -> "About | " <> site_name
    Categories -> "Categories | " <> site_name
    CategoryDetail(slug) -> {
      let display_name = case articles_state {
        Loaded(articles) ->
          case
            list.find(articles, fn(a) {
              string.lowercase(a.category) == string.lowercase(slug)
            })
          {
            Ok(a) -> a.category
            Error(_) -> slug
          }
        _ -> slug
      }
      display_name <> " | " <> site_name
    }
    ArticleDetail(id) ->
      case articles_state {
        Loaded(articles) ->
          case list.find(articles, fn(a) { a.id == id }) {
            Ok(a) -> a.title <> " | " <> site_name
            Error(_) -> "Article not found | " <> site_name
          }
        _ -> site_name
      }
    NotFound -> "404 Not Found | " <> site_name
  }
}

fn update_title_effect(
  route: Route,
  articles: RemoteData(List(Article)),
) -> Effect(msg) {
  effect.from(fn(_) { set_title(page_title(route, articles)) })
}

fn with_articles(
  state: RemoteData(List(Article)),
  render: fn(List(Article)) -> Element(Msg),
) -> Element(Msg) {
  case state {
    Loading | Failed(_) -> element.none()

    Loaded(articles) ->
      html.div([class("animate-fade-in")], [
        render(articles),
      ])
  }
}

fn view(model: Model) -> Element(Msg) {
  html.div(
    [
      class(
        "min-h-screen flex flex-col bg-white text-neutral-900 max-w-4xl mx-auto px-6 py-10 md:px-16 md:py-16",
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
      header(model.route),
      html.main([attribute.id("main-content"), class("flex-1")], [
        case model.route {
          Home -> with_articles(model.articles, home)
          About -> about()
          Categories -> with_articles(model.articles, categories_page)
          CategoryDetail(slug) ->
            with_articles(model.articles, fn(articles) {
              category_detail_page(slug, articles)
            })
          ArticleDetail(id) ->
            with_articles(model.articles, fn(articles) { article(articles, id) })
          NotFound -> not_found()
        },
      ]),
      footer(),
    ],
  )
}

fn home(articles: List(Article)) -> Element(Msg) {
  let sorted = sort_articles(articles)

  let years =
    sorted
    |> list.map(fn(a) { string.slice(a.published_at, 0, 4) })
    |> list.unique()

  let year_sections =
    list.map(years, fn(year) {
      let year_articles =
        list.filter(sorted, fn(a) { string.starts_with(a.published_at, year) })
      article_section(year, year_articles)
    })

  html.div([], [
    hero(),
    html.div([class("space-y-16")], year_sections),
  ])
}

fn about() -> Element(Msg) {
  html.div([], [
    html.header([class("mb-16 max-w-md")], [
      html.h1(
        [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
        [text("About")],
      ),
      html.p([class("text-sm md:text-base leading-relaxed text-neutral-600")], [
        text("このサイトと私についての簡単な紹介です。"),
      ]),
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
              text("プログラミング、デザイン、ジェネラティブアートなど、日々の試行錯誤やメモを書き残しています。"),
            ]),
            html.p([], [
              text("静かで読みやすい個人サイトを目指して、Gleam と Lustre と Tailwind CSS で作っています。"),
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
  ])
}

fn link_item(label: String, url: String) -> Element(msg) {
  html.li([class("py-4 flex items-baseline justify-between gap-4")], [
    external_link(
      url,
      label,
      "text-sm md:text-base font-medium hover:underline",
    ),
    html.span([class("text-xs text-neutral-500")], [text(url)]),
  ])
}

fn article(articles: List(Article), id: Int) -> Element(Msg) {
  case list.find(articles, fn(a) { a.id == id }) {
    Ok(a) -> {
      let category_slug = string.lowercase(a.category)

      html.article([], [
        html.header([class("mb-16 max-w-2xl")], [
          back_link("/", "All articles"),
          html.h1(
            [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
            [text(a.title)],
          ),
          html.div([class("flex items-center gap-4 text-xs text-neutral-500")], [
            html.time([attribute.datetime(a.published_at)], [
              text(a.published_at),
            ]),
            html.span([attribute.aria_hidden(True)], [text("·")]),
            html.a(
              [
                attribute.href("/categories/" <> category_slug),
                class("hover:text-neutral-900 hover:underline"),
              ],
              [text(a.category)],
            ),
          ]),
        ]),
        case a.body {
          Some(blocks) ->
            html.div(
              [
                class(
                  "border-t border-neutral-200 pt-8 max-w-2xl space-y-6 animate-fade-in",
                ),
              ],
              list.map(blocks, render_block),
            )
          None ->
            html.div([class("border-t border-neutral-200 pt-8 max-w-2xl")], [])
        },
      ])
    }
    Error(_) -> article_not_found(articles)
  }
}

fn render_block(block: ContentBlock) -> Element(msg) {
  case block {
    Paragraph(content) ->
      html.p(
        [
          class("text-sm md:text-base leading-relaxed text-neutral-800"),
        ],
        [text(content)],
      )

    Heading(heading_text) ->
      html.h2(
        [
          class(
            "text-lg md:text-xl font-semibold tracking-tight text-neutral-900 pt-6",
          ),
        ],
        [text(heading_text)],
      )

    CodeBlock(lang, code_text) ->
      html.figure(
        [
          class(
            "my-6 rounded-md border border-neutral-200 bg-neutral-50 overflow-hidden",
          ),
        ],
        [
          case lang {
            "" -> element.none()
            _ ->
              html.figcaption(
                [
                  class(
                    "px-4 py-1.5 border-b border-neutral-200 text-xs font-mono text-neutral-500 select-none",
                  ),
                ],
                [text(lang)],
              )
          },
          html.pre(
            [
              class(
                "p-4 overflow-x-auto text-xs md:text-sm font-mono leading-relaxed text-neutral-800",
              ),
            ],
            [html.code([], [text(code_text)])],
          ),
        ],
      )
  }
}

fn article_not_found(articles: List(Article)) -> Element(Msg) {
  let recent =
    articles
    |> sort_articles()
    |> list.take(3)

  html.div([], [
    html.header([class("mb-16 max-w-md")], [
      back_link("/", "All articles"),
      html.h1(
        [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
        [text("Article not found")],
      ),
      html.p([class("text-sm md:text-base leading-relaxed text-neutral-600")], [
        text("指定された記事は削除されたか、URLが変更された可能性があります。"),
      ]),
    ]),
    two_column_section("Recent Articles", article_list(recent)),
  ])
}

fn not_found() -> Element(msg) {
  html.div([], [
    html.header([class("mb-12 max-w-md")], [
      back_link("/", "Back to home"),
      html.h1([class("text-2xl md:text-3xl font-semibold tracking-tight")], [
        text("404 Not Found"),
      ]),
    ]),
    html.div([class("flex flex-col items-center text-center py-4")], [
      html.figure([class("mb-8")], [
        html.picture([], [
          html.source([
            attribute.srcset("/404NotFound.avif"),
            attribute.type_("image/avif"),
          ]),
          html.source([
            attribute.srcset("/404NotFound.webp"),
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
          text("お探しのページは見つかりませんでした。URLが間違っているか、移動した可能性があります。"),
        ],
      ),
    ]),
  ])
}

fn categories_page(articles: List(Article)) -> Element(msg) {
  let categories =
    articles
    |> list.map(fn(a) { a.category })
    |> list.unique()

  html.div([], [
    // 見出しエリア（category_detail_page と同じ余白・サイズ感に統一）
    html.header([class("mb-16 max-w-md")], [
      html.h1(
        [class("text-2xl md:text-3xl font-semibold tracking-tight mb-3")],
        [text("Categories")],
      ),
      html.p([class("text-sm md:text-base leading-relaxed text-neutral-600")], [
        text("トピックごとの記事一覧です。"),
      ]),
    ]),
    // 共通の2カラムコンポーネントを呼び出し
    two_column_section(
      "All Topics",
      html.ul(
        [class("divide-y divide-neutral-200")],
        list.map(categories, fn(cat) {
          let count = list.count(articles, fn(a) { a.category == cat })
          let slug = string.lowercase(cat)

          html.li([class("py-4 flex items-baseline justify-between gap-4")], [
            html.a(
              [
                attribute.href("/categories/" <> slug),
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
  ])
}

fn category_detail_page(
  category_slug: String,
  articles: List(Article),
) -> Element(msg) {
  let filtered =
    articles
    |> list.filter(fn(a) {
      string.lowercase(a.category) == string.lowercase(category_slug)
    })
    |> sort_articles()

  let display_name = case filtered {
    [first, ..] -> first.category
    [] -> category_slug
  }

  html.div([], [
    // 見出しエリア（余計な div を削減）
    html.header([class("mb-16 max-w-md")], [
      back_link("/categories", "All categories"),
      html.h1(
        [class("text-2xl md:text-3xl font-semibold tracking-tight mb-2")],
        [text(display_name)],
      ),
      html.p([class("text-sm text-neutral-500")], [
        text(int.to_string(list.length(filtered)) <> " articles"),
      ]),
    ]),
    // コンテンツエリア（0件分岐 ＋ 共通コンポーネント呼び出し）
    case filtered {
      [] ->
        html.p(
          [class("border-t border-neutral-200 pt-8 text-sm text-neutral-500")],
          [text("このカテゴリの記事はまだありません。")],
        )
      _ -> two_column_section("Articles", article_list(filtered))
    },
  ])
}

fn sort_articles(articles: List(Article)) -> List(Article) {
  list.sort(articles, fn(a, b) {
    order.break_tie(
      string.compare(b.published_at, a.published_at),
      int.compare(b.id, a.id),
    )
  })
}

// カテゴリ詳細用のシンプルな記事リスト（矢印・装飾spanなし）
fn article_list(articles: List(Article)) -> Element(msg) {
  html.ul(
    [class("divide-y divide-neutral-200")],
    list.map(articles, fn(a) {
      html.li([class("py-4 flex items-baseline justify-between gap-4")], [
        html.a(
          [
            attribute.href("/articles/" <> int.to_string(a.id)),
            class("text-sm md:text-base font-medium hover:underline"),
          ],
          [text(a.title)],
        ),
        html.time(
          [
            attribute.datetime(a.published_at),
            class("text-xs text-neutral-500 shrink-0"),
          ],
          [text(a.published_at)],
        ),
      ])
    }),
  )
}

fn article_section(year: String, articles: List(Article)) -> Element(msg) {
  two_column_section(
    year,
    html.ul(
      [class("divide-y divide-neutral-200")],
      list.map(articles, fn(a) {
        let slug = string.lowercase(a.category)
        html.li([class("py-4 flex items-baseline justify-between gap-4")], [
          html.a(
            [
              attribute.href("/articles/" <> int.to_string(a.id)),
              class("text-sm md:text-base font-medium hover:underline"),
            ],
            [text(a.title)],
          ),
          html.a(
            [
              attribute.href("/categories/" <> slug),
              class("text-xs text-neutral-500 hover:text-neutral-900 shrink-0"),
            ],
            [text(a.category)],
          ),
        ])
      }),
    ),
  )
}

fn two_column_section(heading: String, content: Element(msg)) -> Element(msg) {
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

fn hero() -> Element(msg) {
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
          attribute.href("/categories/programming"),
          class(
            "underline decoration-neutral-300 underline-offset-4 hover:decoration-neutral-800",
          ),
        ],
        [text("programming")],
      ),
      text(", "),
      html.a(
        [
          attribute.href("/categories/design"),
          class(
            "underline decoration-neutral-300 underline-offset-4 hover:decoration-neutral-800",
          ),
        ],
        [text("design")],
      ),
      text(" & "),
      html.a(
        [
          attribute.href("/categories/art"),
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

fn header(current_route: Route) -> Element(msg) {
  html.header([class("flex items-center justify-between mb-20 md:mb-28")], [
    html.a(
      [
        attribute.href("/"),
        ..case current_route {
          Home -> [attribute.aria_current("page")]
          _ -> []
        }
      ]
        |> list.append([class("text-xl font-bold tracking-tighter")]),
      [text("lillian")],
    ),
    html.nav([attribute.aria_label("Main navigation")], [
      html.ul([class("flex items-center gap-6 text-sm text-neutral-600")], [
        nav_item("/about", "About", current_route == About),
        nav_item("/categories", "Categories", case current_route {
          Categories | CategoryDetail(_) -> True
          _ -> False
        }),
      ]),
    ]),
  ])
}

fn nav_item(href: String, label: String, is_current: Bool) -> Element(msg) {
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

fn footer() -> Element(msg) {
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
        html.p([], [text("\u{00A9} 2026 lillian")]),
      ]),
      html.nav([attribute.aria_label("footer navigation")], [
        html.ul([class("flex items-center gap-5 shrink-0")], [
          // html.li([], [
          //   html.a(
          //     [
          //       attribute.href("/feed.xml"),
          //       class(
          //         "underline decoration-neutral-300 underline-offset-4 hover:text-neutral-900 hover:decoration-neutral-800",
          //       ),
          //     ],
          //     [text("RSS")],
          //   ),
          // ]),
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

fn external_link(
  url: String,
  label: String,
  class_name: String,
) -> Element(msg) {
  html.a(
    [
      attribute.href(url),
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

fn back_link(href: String, label: String) -> Element(msg) {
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

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
