import blogatto
import blogatto/error
import gleam/result
import lustre/element
import simplifile
import site/config

pub fn main() -> Nil {
  let build_result = {
    use _ <- result.try(
      config.config()
      |> blogatto.build()
      |> result.map_error(error.describe_error),
    )

    let html_404 =
      config.not_found_page()
      |> element.to_document_string()

    simplifile.write(to: "./dist/404.html", contents: html_404)
    |> result.map_error(simplifile.describe_error)
  }

  case build_result {
    Ok(Nil) -> Nil
    Error(msg) -> panic as { "Build failed: " <> msg }
  }
}
