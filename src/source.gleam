// 地址里的 src 是短形式，取内容时补全，解析时剥掉。
// 两侧必须用同一份规则，否则链接会静默 404。
import gleam/string

pub fn wrap(src: String) -> String {
  let src = case src |> string.starts_with("bin/") {
    True -> src
    False -> "bin/" <> src
  }
  let src = case src |> string.ends_with(".x") {
    True -> src <> ".png"
    False -> src
  }
  let src = case src |> string.ends_with(".x.png") {
    True -> src
    False -> src <> ".x.png"
  }
  src
}

pub fn unwrap(src: String) -> String {
  src
  |> string.remove_suffix(".x")
  |> string.remove_suffix(".x.png")
  |> string.remove_prefix("bin/")
}
