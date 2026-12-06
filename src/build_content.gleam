import gleam/int
import gleam/io
import gleam/json
import gleam/list
import gleam/option
import gleam/result
import gleam/string
import jot
import simplifile
import tom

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
    body: List(ContentBlock),
  )
}

pub fn main() {
  let content_dir = "content/articles"
  let out_dir = "assets/data"
  let articles_out_dir = out_dir <> "/articles"

  let assert Ok(_) = simplifile.create_directory_all(articles_out_dir)
  let assert Ok(files) = simplifile.read_directory(content_dir)

  let articles =
    files
    |> list.filter(fn(f) { string.ends_with(f, ".dj") })
    |> list.sort(string.compare)
    |> list.map(fn(filename) {
      let path = content_dir <> "/" <> filename
      let assert Ok(raw) = simplifile.read(path)
      case parse_djot_article(raw) {
        Ok(article) -> article
        Error(err) -> panic as { "Failed to parse " <> path <> ": " <> err }
      }
    })
    // 新しい記事順（id 降順）にソート
    |> list.sort(fn(a, b) { int.compare(b.id, a.id) })

  // 1. 個別記事 JSON（public/data/articles/{id}.json）
  list.each(articles, fn(article) {
    let path = articles_out_dir <> "/" <> int.to_string(article.id) <> ".json"
    let json_str = json.to_string(encode_article_full(article))
    let assert Ok(_) = simplifile.write(path, json_str)
  })

  // 2. 一覧用の超軽量 JSON（public/data/index.json — body を含まない）
  let index_json = json.to_string(json.array(articles, encode_article_summary))
  let assert Ok(_) = simplifile.write(out_dir <> "/index.json", index_json)

  // 3. アイドル時プリフェッチ用の全件 JSON（public/data/all.json）
  let all_json = json.to_string(json.array(articles, encode_article_full))
  let assert Ok(_) = simplifile.write(out_dir <> "/all.json", all_json)

  io.println(
    "Built " <> int.to_string(list.length(articles)) <> " Djot articles.",
  )
}

// --- TOML フロントマター & Djot パース ---

fn parse_djot_article(raw: String) -> Result(Article, String) {
  use #(fm, body_raw) <- result.try(split_toml_frontmatter(raw))
  use parsed <- result.try(
    tom.parse(fm) |> result.replace_error("Invalid TOML syntax"),
  )

  use id <- result.try(
    tom.get_int(parsed, ["id"])
    |> result.replace_error("Missing or invalid integer field 'id'"),
  )
  use title <- result.try(
    tom.get_string(parsed, ["title"])
    |> result.replace_error("Missing or invalid string field 'title'"),
  )
  use category <- result.try(
    tom.get_string(parsed, ["category"])
    |> result.replace_error("Missing or invalid string field 'category'"),
  )
  use published_at <- result.try(
    tom.get_string(parsed, ["published_at"])
    |> result.replace_error("Missing or invalid string field 'published_at'"),
  )

  let doc = jot.parse(body_raw)
  let body = containers_to_blocks(doc.content)

  Ok(Article(id:, title:, category:, published_at:, body:))
}

fn split_toml_frontmatter(raw: String) -> Result(#(String, String), String) {
  let normalized = string.replace(raw, "\r\n", "\n")
  case string.split_once(normalized, "+++\n") {
    Ok(#("", rest)) ->
      case string.split_once(rest, "\n+++\n") {
        Ok(#(fm, body)) -> Ok(#(fm, body))
        Error(_) -> Error("Closing frontmatter delimiter '+++' not found")
      }
    _ -> Error("Frontmatter must start with '+++'")
  }
}

// --- jot AST -> ContentBlock 変換 ---

fn containers_to_blocks(containers: List(jot.Container)) -> List(ContentBlock) {
  list.filter_map(containers, fn(container) {
    case container {
      jot.Paragraph(_, content) -> Ok(Paragraph(text: inline_to_text(content)))

      jot.Heading(_, _level, content) ->
        Ok(Heading(text: inline_to_text(content)))

      jot.Codeblock(_, lang, code) ->
        Ok(CodeBlock(lang: option.unwrap(lang, ""), code: string.trim_end(code)))

      _ -> Error(Nil)
    }
  })
}

fn inline_to_text(inlines: List(jot.Inline)) -> String {
  inlines
  |> list.map(fn(inline) {
    case inline {
      jot.Text(t) | jot.Code(t) -> t
      jot.Strong(children)
      | jot.Emphasis(children)
      | jot.Delete(children)
      | jot.Insert(children)
      | jot.Mark(children)
      | jot.Superscript(children)
      | jot.Subscript(children) -> inline_to_text(children)
      jot.Link(_, children, _) | jot.Span(_, children) ->
        inline_to_text(children)
      jot.Linebreak -> " "
      _ -> ""
    }
  })
  |> string.concat
}

// --- JSON エンコーダー ---

fn encode_article_summary(a: Article) -> json.Json {
  json.object([
    #("id", json.int(a.id)),
    #("title", json.string(a.title)),
    #("category", json.string(a.category)),
    #("published_at", json.string(a.published_at)),
  ])
}

fn encode_article_full(a: Article) -> json.Json {
  json.object([
    #("id", json.int(a.id)),
    #("title", json.string(a.title)),
    #("category", json.string(a.category)),
    #("published_at", json.string(a.published_at)),
    #("body", json.array(a.body, encode_block)),
  ])
}

fn encode_block(block: ContentBlock) -> json.Json {
  case block {
    Paragraph(text) ->
      json.object([
        #("type", json.string("paragraph")),
        #("text", json.string(text)),
      ])
    Heading(text) ->
      json.object([
        #("type", json.string("heading")),
        #("text", json.string(text)),
      ])
    CodeBlock(lang, code) ->
      json.object([
        #("type", json.string("code")),
        #("lang", json.string(lang)),
        #("code", json.string(code)),
      ])
  }
}
