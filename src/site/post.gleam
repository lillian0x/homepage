import blogatto/post.{type Post}
import gleam/dict
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/result
import gleam/string
import gleam/time/calendar
import gleam/time/timestamp

pub fn sort_posts(posts: List(Post(Nil))) -> List(Post(Nil)) {
  list.sort(posts, fn(a, b) {
    order.break_tie(
      timestamp.compare(b.date, a.date),
      string.compare(b.slug, a.slug),
    )
  })
}

pub fn format_date(date: timestamp.Timestamp) -> String {
  date
  |> timestamp.to_rfc3339(calendar.utc_offset)
  |> string.slice(0, 10)
}

pub fn post_year(p: Post(Nil)) -> String {
  format_date(p.date)
  |> string.slice(0, 4)
}

pub fn post_category(p: Post(Nil)) -> String {
  dict.get(p.extras, "category")
  |> result.unwrap("Uncategorized")
}

pub fn post_description(
  p: Post(Nil),
  category: String,
  site_name: String,
) -> String {
  case p.description {
    "" ->
      case p.excerpt {
        "" ->
          p.title
          <> " — an article on "
          <> category
          <> " by "
          <> site_name
          <> "."
        exc -> exc
      }
    desc -> desc
  }
}

pub fn adjacent_posts(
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
