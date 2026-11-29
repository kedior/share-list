import ffi/ffi
import gleam/int
import gleam/javascript/promise
import gleam/list
import gleam/result
import gleam/string
import lustre/effect
import plinth/browser/document

pub fn await_get_content(
  src: String,
  key: String,
  callback: fn(Result(String, Nil)) -> Nil,
) {
  {
    use res <- promise.await({
      use bits <- promise.try_await(ffi.decode_data_from_img(src))
      ffi.decrypt_data(bits, key)
    })
    callback(res)
    promise.resolve(Nil)
  }
  Nil
}

pub fn guess_title(content: String) -> String {
  let tags = ["h1", "h2", "h3", "h4", "h5", "h6"]
  {
    use tag <- list.find_map(tags)
    let open_tag = "<" <> tag <> ">"
    let close_tag = "</" <> tag <> ">"

    let trimd = string.trim_start(content)
    use trimd <- result.try(case trimd |> string.starts_with(open_tag) {
      True -> Ok(trimd)
      False -> Error(Nil)
    })
    use #(title, _) <- result.try(
      trimd |> string.remove_prefix(open_tag) |> string.split_once(close_tag),
    )
    Ok(title)
  }
  |> result.unwrap("Awesome Page")
}

// 有些 .md 里存的是整份 HTML 文档，解出来要换个页面渲染。
pub fn is_full_html(content: String) -> Bool {
  let head = content |> string.trim_start
  list.any(["<!DOCTYPE html", "<!doctype html", "<html"], fn(prefix) {
    head |> string.starts_with(prefix)
  })
}

fn random_str(len: Int, from: String) {
  case len {
    0 -> ""
    _ ->
      random_str(len - 1, from)
      <> {
        from
        |> string.length
        |> int.random
        |> string.slice(from, _, 1)
      }
  }
}

const numbers_strings = "0123456789"

const lower_strings = "abcdefghijklmnopqrstuvwxyz"

const mix_strings = numbers_strings <> lower_strings

// 页面外面那层标签的名字，每次加载都不一样。
pub fn random_tag_name() {
  random_str(1, lower_strings) <> "-" <> random_str(4, mix_strings)
}

pub fn set_title_effect(title: String) -> effect.Effect(message) {
  use _dispatch <- effect.from()
  document.set_title(title)
}
