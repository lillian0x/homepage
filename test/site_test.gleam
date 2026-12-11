import blogatto/post.{type Post, Post}
import gleam/dict
import gleam/option.{None, Some}
import gleam/string
import gleam/time/timestamp
import gleeunit
import lustre/element
import lustre/element/html
import site/config
import site/layout.{
  ArticlePage, Indexable, NoIndex, PageMeta, StandardPage, document_shell,
}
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
    title: title,
    slug: slug,
    url: "/articles/" <> slug,
    date: timestamp.from_unix_seconds(unix_seconds),
    description: "",
    excerpt: "",
    featured_image: None,
    language: None,
    extras: dict.from_list(extras),
    contents: [],
  )
}

// --- site/post のテスト ---

pub fn format_date_returns_iso_calendar_date_test() {
  // 2026-03-01T00:00:00Z
  let sample_timestamp = timestamp.from_unix_seconds(1_772_323_200)
  assert site_post.format_date(sample_timestamp) == "2026-03-01"
}

pub fn post_year_extracts_four_digit_year_test() {
  let sample_post = make_post("post-1", "Title", 1_772_323_200, [])
  assert site_post.post_year(sample_post) == "2026"
}

pub fn sort_posts_orders_newest_first_and_breaks_ties_by_slug_test() {
  let older_post = make_post("older", "Older Post", 1_700_000_000, [])
  let newer_post_b = make_post("b-post", "B Post", 1_772_323_200, [])
  let newer_post_a = make_post("a-post", "A Post", 1_772_323_200, [])

  let sorted_posts =
    site_post.sort_posts([older_post, newer_post_b, newer_post_a])

  assert sorted_posts == [newer_post_a, newer_post_b, older_post]
}

pub fn post_category_defaults_to_uncategorized_when_missing_or_blank_test() {
  let missing_category_post = make_post("post-1", "Title", 1_772_323_200, [])
  let blank_category_post =
    make_post("post-2", "Title", 1_772_323_200, [#("category", "   ")])

  assert site_post.post_category(missing_category_post) == "Uncategorized"
  assert site_post.post_category(blank_category_post) == "Uncategorized"
}

pub fn post_category_reads_trimmed_value_from_extras_test() {
  let categorized_post =
    make_post("post-1", "Title", 1_772_323_200, [
      #("category", " Programming "),
    ])
  assert site_post.post_category(categorized_post) == "Programming"
}

pub fn heading_to_slug_normalizes_case_and_spaces_test() {
  assert site_post.heading_to_slug("Generative Art") == "generative-art"
}

pub fn unique_categories_deduplicates_and_sorts_alphabetically_test() {
  let posts = [
    make_post("a", "A", 1_772_323_200, [#("category", "Programming")]),
    make_post("b", "B", 1_772_323_200, [#("category", "Design")]),
    make_post("c", "C", 1_772_323_200, [#("category", "Programming")]),
  ]
  assert site_post.unique_categories(posts) == ["Design", "Programming"]
}

pub fn post_description_follows_priority_order_test() {
  let explicit_post =
    Post(
      ..make_post("post-1", "Title", 1_772_323_200, []),
      description: "Explicit description",
      excerpt: "Fallback excerpt",
    )
  let excerpt_post =
    Post(
      ..make_post("post-2", "Title", 1_772_323_200, []),
      description: "",
      excerpt: "Fallback excerpt",
    )
  let fallback_post = make_post("post-3", "My Title", 1_772_323_200, [])

  assert site_post.post_description(explicit_post, "Programming", "lillian")
    == "Explicit description"
  assert site_post.post_description(excerpt_post, "Programming", "lillian")
    == "Fallback excerpt"
  assert site_post.post_description(fallback_post, "Programming", "lillian")
    == "My Title — an article on Programming by lillian."
}

pub fn group_posts_by_year_groups_descending_test() {
  let post_2025 = make_post("old", "Old", 1_740_787_200, [])
  let post_2026_jan = make_post("jan", "Jan", 1_767_225_600, [])
  let post_2026_mar = make_post("mar", "Mar", 1_772_323_200, [])

  let grouped =
    site_post.group_posts_by_year([post_2025, post_2026_jan, post_2026_mar])

  assert grouped
    == [
      #("2026", [post_2026_mar, post_2026_jan]),
      #("2025", [post_2025]),
    ]
}

pub fn adjacent_posts_returns_newer_and_older_neighbors_test() {
  let oldest_post = make_post("oldest", "Oldest", 1_700_000_000, [])
  let middle_post = make_post("middle", "Middle", 1_750_000_000, [])
  let newest_post = make_post("newest", "Newest", 1_772_323_200, [])
  let all_posts = [oldest_post, newest_post, middle_post]

  // 最新記事の隣は #(None, Some(middle))
  assert site_post.adjacent_posts(newest_post, all_posts)
    == #(None, Some(middle_post))

  // 中間記事の隣は #(Some(newest), Some(oldest))
  assert site_post.adjacent_posts(middle_post, all_posts)
    == #(Some(newest_post), Some(oldest_post))

  // 最古記事の隣は #(Some(middle), None)
  assert site_post.adjacent_posts(oldest_post, all_posts)
    == #(Some(middle_post), None)
}

// --- site/layout と site/config の HTML 出力テスト ---

pub fn document_shell_renders_noindex_and_omits_canonical_for_noindex_test() {
  let rendered_html =
    document_shell(
      PageMeta(
        title: "404 Not Found",
        description: "Missing page",
        path: "/404.html",
        image: None,
        indexing: NoIndex,
        kind: StandardPage,
      ),
      html.div([], []),
    )
    |> element.to_document_string()

  assert string.contains(rendered_html, "content=\"noindex, nofollow\"")
  assert !string.contains(rendered_html, "rel=\"canonical\"")
}

pub fn document_shell_renders_json_ld_and_og_image_for_article_test() {
  let rendered_html =
    document_shell(
      PageMeta(
        title: "Sample Article",
        description: "Summary",
        path: "/articles/sample",
        image: Some("/images/cover.png"),
        indexing: Indexable,
        kind: ArticlePage(json_ld: "{\"@type\":\"BlogPosting\"}"),
      ),
      html.div([], []),
    )
    |> element.to_document_string()

  assert string.contains(rendered_html, "application/ld+json")
  assert string.contains(rendered_html, "BlogPosting")
  assert string.contains(rendered_html, "https://amau.cc/images/cover.png")
  assert string.contains(rendered_html, "summary_large_image")
}

pub fn not_found_page_outputs_noindex_and_kawaii_logos_credit_test() {
  let rendered_html =
    config.not_found_page()
    |> element.to_document_string()

  assert string.contains(rendered_html, "content=\"noindex, nofollow\"")
  assert string.contains(rendered_html, "KawaiiLogos")
}
