import blogatto/post.{type Post}
import gleam/dict
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/result
import gleam/string
import gleam/time/calendar
import gleam/time/timestamp

/// 記事を日付の降順（新しい順）にソートする。
/// 同じタイムスタンプの場合はスラッグの辞書順で安定ソートする。
pub fn sort_posts(posts: List(Post(Nil))) -> List(Post(Nil)) {
  list.sort(posts, fn(first, second) {
    order.break_tie(
      timestamp.compare(second.date, first.date),
      string.compare(first.slug, second.slug),
    )
  })
}

/// タイムスタンプを YYYY-MM-DD 形式（UTC基準）に整形する。
pub fn format_date(date: timestamp.Timestamp) -> String {
  date
  |> timestamp.to_rfc3339(calendar.utc_offset)
  |> string.slice(0, 10)
}

/// タイムスタンプから記事の公開年（YYYY）を取得する。
pub fn post_year(post: Post(Nil)) -> String {
  format_date(post.date)
  |> string.slice(0, 4)
}

/// 記事のフロントマター（extras）からカテゴリを取得する。
/// 未設定または空文字の場合は "Uncategorized" にフォールバックする。
pub fn post_category(post: Post(Nil)) -> String {
  extract_category(post)
  |> result.unwrap("Uncategorized")
}

fn extract_category(post: Post(Nil)) -> Result(String, Nil) {
  use raw_category <- result.try(dict.get(post.extras, "category"))
  case string.trim(raw_category) {
    "" -> Error(Nil)
    trimmed -> Ok(trimmed)
  }
}

/// カテゴリ名や見出しを URL アンカー（#slug）や HTML の id 属性用のスラッグに変換する。
pub fn heading_to_slug(heading: String) -> String {
  heading
  |> string.trim()
  |> string.lowercase()
  |> string.replace(" ", "-")
}

/// 全記事から重複のないカテゴリ一覧をアルファベット順で取得する。
pub fn unique_categories(posts: List(Post(Nil))) -> List(String) {
  posts
  |> list.map(post_category)
  |> list.unique()
  |> list.sort(string.compare)
}

/// OGP・meta description・JSON-LD 用の記事説明文を生成する。
pub fn post_description(
  post: Post(Nil),
  category: String,
  site_name: String,
) -> String {
  case post.description {
    "" ->
      case post.excerpt {
        "" ->
          post.title
          <> " — an article on "
          <> category
          <> " by "
          <> site_name
          <> "."
        excerpt -> excerpt
      }
    description -> description
  }
}

/// 記事リストを年ごとのグループ（新しい年順）にまとめる。
pub fn group_posts_by_year(
  posts: List(Post(Nil)),
) -> List(#(String, List(Post(Nil)))) {
  let sorted_posts = sort_posts(posts)
  let years =
    sorted_posts
    |> list.map(post_year)
    |> list.unique()

  list.map(years, fn(year) {
    let year_posts =
      list.filter(sorted_posts, fn(post) { post_year(post) == year })
    #(year, year_posts)
  })
}

/// 記事詳細ページの前後ナビゲーション用に #(新しい記事, 古い記事) を返す。
pub fn adjacent_posts(
  current: Post(Nil),
  all_posts: List(Post(Nil)),
) -> #(Option(Post(Nil)), Option(Post(Nil))) {
  let sorted_posts = sort_posts(all_posts)
  find_adjacent(sorted_posts, current.slug, None)
}

fn find_adjacent(
  posts: List(Post(Nil)),
  target_slug: String,
  newer_post: Option(Post(Nil)),
) -> #(Option(Post(Nil)), Option(Post(Nil))) {
  case posts {
    [] -> #(None, None)
    [head, ..tail] ->
      case head.slug == target_slug {
        True -> #(newer_post, list.first(tail) |> option.from_result())
        False -> find_adjacent(tail, target_slug, Some(head))
      }
  }
}
