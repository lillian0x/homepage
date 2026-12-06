import blogatto
import blogatto/error
import gleam/io
import site/site

pub fn main() -> Nil {
  case blogatto.build(site.config()) {
    Ok(Nil) -> io.println("Site built successfully!")
    Error(err) -> io.println("Build failed: " <> error.describe_error(err))
  }
}
