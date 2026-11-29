import lustre/attribute as attr
import lustre/element.{type Element}
import lustre/element/html
import styles/modules/loading_module_css as css

pub fn view() -> Element(message) {
  let body =
    html.div([attr.class(css.loader)], [
      html.span([attr.class(css.label)], [html.text("Loading")]),
      html.div([attr.class(css.track)], [html.div([attr.class(css.bar)], [])]),
    ])

  element.fragment([
    html.style([], css.css),
    html.div([attr.class(css.page)], [body]),
  ])
}
