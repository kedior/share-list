// 地址到页面类型的唯一映射。parse 和 to_href 都是纯函数，方便锁住历史形态。
//
// 兼容三种来历：
//   1. v1 query 形态：#d=html&src=X&key=Y，filename 之类的多余参数忽略
//   2. v1 search 形态：?src=X&key=Y，优先级高于 hash
//   3. 现行路径形态：#/X/Y 与 #/html/X/Y
import gleam/dict
import gleam/list
import gleam/option.{type Option}
import gleam/result
import gleam/string
import gleam/uri
import source

pub type Route {
  Markdown(src: String, key: String)
  RawHtml(src: String, key: String)
  Download(src: String, key: String)
  Loading
  NotFound
}

pub fn parse(hash: String, search: String) -> Route {
  let hash_params = case hash |> string.contains("=") {
    True -> parse_query(hash)
    False -> parse_path(hash)
  }
  let params = dict.merge(hash_params, parse_query(search))

  case params |> dict.get("d") |> result.unwrap("") {
    "loading" | "load" -> Loading
    "fallback" | "404" -> NotFound
    page_type ->
      case source_of(params) {
        option.None -> NotFound
        option.Some(#(src, key)) ->
          case page_type {
            "download" -> Download(src, key)
            "html" -> RawHtml(src, key)
            _ -> Markdown(src, key)
          }
      }
  }
}

// 只产出路径形态。带 src 的三种才能安全重写，loading 和 404 没有 src，
// 写成路径会因为段数不够被解析成别的东西。
pub fn to_href(route: Route) -> String {
  case route {
    Markdown(src, key) -> "#/" <> src <> "/" <> key
    RawHtml(src, key) -> "#/html/" <> src <> "/" <> key
    Download(src, key) -> "#/download/" <> src <> "/" <> key
    Loading -> "#/loading"
    NotFound -> "#/404"
  }
}

pub fn is_content(route: Route) -> Bool {
  case route {
    Markdown(..) | RawHtml(..) | Download(..) -> True
    _ -> False
  }
}

fn source_of(params: dict.Dict(String, String)) -> Option(#(String, String)) {
  case dict.get(params, "src"), dict.get(params, "key") {
    Ok(src), Ok(key) -> option.Some(#(source.unwrap(src), key))
    _, _ -> option.None
  }
}

fn parse_query(query: String) -> dict.Dict(String, String) {
  query |> uri.parse_query |> result.unwrap([]) |> dict.from_list
}

fn parse_path(path: String) -> dict.Dict(String, String) {
  case path |> string.split("/") |> list.filter(fn(part) { part != "" }) {
    [src, key] -> [#("src", src), #("key", key)]
    [page_type, src, key] -> [#("d", page_type), #("src", src), #("key", key)]
    _ -> []
  }
  |> dict.from_list
}
