import gleam/string
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import styles/hljs_ant_design_css
import styles/mdparser_css
import styles/modules/markdown_module_css as css
import utils

// 内容以这个标记结尾时，正文在 .y.png 里，需要再取一次。
const lazy_flag = "<!-- lazy start -->"

pub fn view(content: String) -> Element(message) {
  let body =
    element.unsafe_raw_html(
      "",
      "div",
      [attribute.class(css.markdown)],
      content,
    )

  element.fragment([
    html.style([], css.css),
    html.style([], hljs_ant_design_css.css),
    html.style([], mdparser_css.css),
    html.div([attribute.class(css.container)], [
      body,
    ]),
  ])
}

pub fn needs_lazy(content: String) -> Bool {
  content |> string.ends_with(lazy_flag)
}

pub fn load_lazy(src: String, key: String) -> Effect(Result(String, Nil)) {
  let lazy_src = src |> string.replace(".x.png", ".y.png")
  use dispatch <- effect.from()
  utils.await_get_content(lazy_src, key, dispatch)
}