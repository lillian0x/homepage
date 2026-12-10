import blogatto/post.{type Post, Post}
import gleam/dict
import gleam/list
import gleam/option.{None, Some}
import gleam/time/timestamp
import gleeunit
import site/post as site_post

pub fn main() -> Nil {
  gleeunit.main()
}

fn make_post(
  slug: String,
  title: String,
  unix_seconds: Int,
  extras: List(#(String, String)),
) -> Post(Nil) {
  Post(
    slug: slug,
    title: title,
    date: timestamp.from_unix_seconds(unix_seconds),
    contents: [],
    extras: dict.from_list(extras),
    description: "",
    excerpt: "",
    featured_image: None,
    language: None,
    url: "/articles/" <> slug,
  )
}

pub fn format_date_test() {
  // 2026-03-01 00:00:00 UTC = 1772323200
  let ts = timestamp.from_unix_seconds(1_772_323_200)
  assert site_post.format_date(ts) == "2026-03-01"
}

pub fn post_year_test() {
  let p = make_post("first", "First Post", 1_772_323_200, [])
  assert site_post.post_year(p) == "2026"
}

// --- sort_posts ---

pub fn sort_posts_by_date_desc_test() {
  let old = make_post("old", "Old", 1_772_323_200, [])
  let mid = make_post("mid", "Mid", 1_772_409_600, [])
  let new = make_post("new", "New", 1_772_496_000, [])

  let sorted = site_post.sort_posts([old, new, mid])
  assert list.map(sorted, fn(p) { p.slug }) == ["new", "mid", "old"]
}

pub fn sort_posts_tie_break_by_slug_desc_test() {
  // 同じタイムスタンプの場合は slug の降順で決定的に並ぶこと
  let a = make_post("alpha", "Alpha", 1_772_323_200, [])
  let b = make_post("beta", "Beta", 1_772_323_200, [])

  let sorted = site_post.sort_posts([a, b])
  assert list.map(sorted, fn(p) { p.slug }) == ["beta", "alpha"]
}

// --- post_category ---

pub fn post_category_present_test() {
  let p =
    make_post("post-1", "Title", 1_772_323_200, [#("category", "Programming")])
  assert site_post.post_category(p) == "Programming"
}

pub fn post_category_fallback_test() {
  let p = make_post("post-1", "Title", 1_772_323_200, [])
  assert site_post.post_category(p) == "Uncategorized"
}

// --- post_description ---

pub fn post_description_prefers_description_test() {
  let p =
    Post(
      ..make_post("post-1", "My Title", 1_772_323_200, []),
      description: "Explicit description",
      excerpt: "Fallback excerpt",
    )
  assert site_post.post_description(p, "Programming", "lillian")
    == "Explicit description"
}

pub fn post_description_falls_back_to_excerpt_test() {
  let p =
    Post(
      ..make_post("post-1", "My Title", 1_772_323_200, []),
      description: "",
      excerpt: "Fallback excerpt",
    )
  assert site_post.post_description(p, "Programming", "lillian")
    == "Fallback excerpt"
}

pub fn post_description_generates_default_test() {
  let p = make_post("post-1", "My Title", 1_772_323_200, [])
  assert site_post.post_description(p, "Programming", "lillian")
    == "My Title — an article on Programming by lillian."
}

// --- adjacent_posts ---

pub fn adjacent_posts_middle_test() {
  let p1 = make_post("p1", "Post 1", 1_772_323_200, [])
  let p2 = make_post("p2", "Post 2", 1_772_409_600, [])
  let p3 = make_post("p3", "Post 3", 1_772_496_000, [])
  let all = [p1, p2, p3]

  // 新しい順は [p3, p2, p1] なので、p2 の Newer は p3、Older は p1
  let #(newer, older) = site_post.adjacent_posts(p2, all)
  assert option.map(newer, fn(p) { p.slug }) == Some("p3")
  assert option.map(older, fn(p) { p.slug }) == Some("p1")
}

pub fn adjacent_posts_newest_and_oldest_test() {
  let p1 = make_post("p1", "Post 1", 1_772_323_200, [])
  let p2 = make_post("p2", "Post 2", 1_772_409_600, [])
  let all = [p1, p2]

  let #(newer_for_latest, older_for_latest) = site_post.adjacent_posts(p2, all)
  assert newer_for_latest == None
  assert option.map(older_for_latest, fn(p) { p.slug }) == Some("p1")

  let #(newer_for_oldest, older_for_oldest) = site_post.adjacent_posts(p1, all)
  assert option.map(newer_for_oldest, fn(p) { p.slug }) == Some("p2")
  assert older_for_oldest == None
}
