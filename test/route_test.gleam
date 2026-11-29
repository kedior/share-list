import gleam/list
import gleam/string
import gleeunit/should
import route

// hash 由 plinth 读取，已经去掉了开头的 "#"；
// search 同理去掉 "?"。测试按这个形态喂字符串。

pub fn path_markdown_test() {
  route.parse("/abc/xyz", "")
  |> should.equal(route.Markdown("abc", "xyz"))
}

pub fn path_html_test() {
  route.parse("/html/abc/xyz", "")
  |> should.equal(route.RawHtml("abc", "xyz"))
}

pub fn path_download_test() {
  route.parse("/download/abc/xyz", "")
  |> should.equal(route.Download("abc", "xyz"))
}

pub fn legacy_query_markdown_test() {
  route.parse("src=abc&key=xyz", "")
  |> should.equal(route.Markdown("abc", "xyz"))
}

pub fn legacy_query_html_test() {
  route.parse("d=html&src=abc&key=xyz", "")
  |> should.equal(route.RawHtml("abc", "xyz"))
}

pub fn legacy_query_download_ignores_filename_test() {
  route.parse("d=download&src=abc&key=xyz&filename=a.pdf", "")
  |> should.equal(route.Download("abc", "xyz"))
}

pub fn legacy_search_form_test() {
  route.parse("", "src=abc&key=xyz")
  |> should.equal(route.Markdown("abc", "xyz"))
}

pub fn search_wins_over_hash_test() {
  route.parse("d=html&src=abc&key=xyz", "src=ccc&key=ddd")
  |> should.equal(route.RawHtml("ccc", "ddd"))
}

pub fn loading_route_test() {
  route.parse("d=loading", "") |> should.equal(route.Loading)
  route.parse("d=load", "") |> should.equal(route.Loading)
}

pub fn explicit_not_found_test() {
  route.parse("d=404", "") |> should.equal(route.NotFound)
  route.parse("d=fallback", "") |> should.equal(route.NotFound)
}

pub fn unknown_page_type_falls_back_to_markdown_test() {
  route.parse("/xyz/abc/def", "")
  |> should.equal(route.Markdown("abc", "def"))
}

pub fn missing_key_is_not_found_test() {
  route.parse("d=html&src=abc", "") |> should.equal(route.NotFound)
  route.parse("", "") |> should.equal(route.NotFound)
  route.parse("/abc", "") |> should.equal(route.NotFound)
}

pub fn wrapped_src_is_unwrapped_test() {
  route.parse("src=bin/abc.x.png&key=xyz", "")
  |> should.equal(route.Markdown("abc", "xyz"))
}

pub fn to_href_round_trip_test() {
  let routes = [
    route.Markdown("abc", "xyz"),
    route.RawHtml("abc", "xyz"),
    route.Download("abc", "xyz"),
  ]
  routes
  |> list.each(fn(r) {
    route.parse(route.to_href(r) |> string.drop_start(_, 1), "")
    |> should.equal(r)
  })
}

