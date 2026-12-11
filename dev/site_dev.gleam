import blogatto/dev
import blogatto/error
import gleam/io
import site/config

pub fn main() {
  case
    config.config()
    |> dev.new()
    |> dev.build_command(
      "./scripts/optimize-images.sh && gleam run && tailwindcss -i src/style.css -o dist/style.css --minify",
    )
    |> dev.port(3000)
    |> dev.start()
  {
    Ok(Nil) -> io.println("Dev server stopped.")
    Error(err) -> io.println("Dev server error: " <> error.describe_error(err))
  }
}
