// 碰浏览器的都放这儿，route.gleam 保持纯函数。
import ffi/ffi
import gleam/result
import plinth/browser/location
import plinth/browser/window

pub fn current_hash() -> String {
  window.self() |> window.location |> location.hash |> result.unwrap("")
}

pub fn current_search() -> String {
  window.self() |> window.location |> location.search |> result.unwrap("")
}

pub fn current_href() -> String {
  window.self() |> window.location |> location.href
}

pub fn replace_state(href: String) -> Nil {
  ffi.history_replace_state(href)
}
