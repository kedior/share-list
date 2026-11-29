import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html
import styles/modules/global_module_css as css

pub fn view() -> Element(message) {
  element.fragment([
    html.style([], css.css),
    html.div([attribute.class(css.fallback)], [
      html.h1([], [
        html.text("Oops! This page galloped away on a unicorn."),
      ]),
      html.img([
        attribute.attribute("src", "./unicorn.png"),
        attribute.attribute("alt", "Lost Unicorn"),
      ]),
    ]),
  ])
}
