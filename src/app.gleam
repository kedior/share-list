// 一个 application，没有子组件。
// 路由是 model 的一部分，页面都是普通 view 函数。
import ffi/ffi
import gleam/string
import lustre
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import pages/download
import pages/fallback
import pages/loading
import pages/markdown
import plinth/browser/window
import route.{type Route}
import source
import styles/katex_css
import styles/latin_modern_css
import styles/modules/global_module_css
import url
import utils

// MODEL -----------------------------------------------------------------------

pub type Status {
  Loading
  MarkdownReady(content: String)
  RawHtmlReady(content: String)
  DownloadState(download.State)
  Failed
}

type Model {
  Model(tag: String, route: Route, status: Status)
}

fn init(_) -> #(Model, Effect(Msg)) {
  #(
    Model(utils.random_tag_name(), route.NotFound, Loading),
    effect.batch([
      utils.set_title_effect("loading"),
      hash_watch_effect(),
    ]),
  )
}

// UPDATE ----------------------------------------------------------------------

type Msg {
  HashChanged
  ContentLoaded(Result(String, Nil))
  LazyLoaded(Result(String, Nil))
  DownloadProgress(Int)
  DownloadLoaded(Result(download.BoxedFile, Nil))
  SaveFile
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    HashChanged -> on_hash_changed(model)
    ContentLoaded(Ok(content)) -> on_content(model, content)
    ContentLoaded(Error(_)) -> #(Model(..model, status: Failed), effect.none())
    LazyLoaded(Ok(content)) -> #(
      Model(..model, status: MarkdownReady(content)),
      effect.none(),
    )
    LazyLoaded(Error(_)) -> #(model, effect.none())
    DownloadProgress(percent) -> #(
      Model(..model, status: DownloadState(download.Reading(percent))),
      effect.none(),
    )
    DownloadLoaded(Ok(boxed_file)) -> #(
      Model(..model, status: DownloadState(download.Ready(boxed_file))),
      utils.set_title_effect(boxed_file.filename),
    )
    DownloadLoaded(Error(_)) -> #(
      Model(..model, status: Failed),
      effect.none(),
    )
    SaveFile -> on_save(model)
  }
}

fn on_save(model: Model) -> #(Model, Effect(Msg)) {
  case model.status {
    DownloadState(download.Ready(boxed_file)) -> case
      download.save(boxed_file)
    {
      True -> #(
        Model(..model, status: DownloadState(download.Saved)),
        effect.none(),
      )
      False -> #(Model(..model, status: Failed), effect.none())
    }
    _ -> #(model, effect.none())
  }
}

fn on_hash_changed(model: Model) -> #(Model, Effect(Msg)) {
  let next = route.parse(url.current_hash(), url.current_search())
  #(
    Model(..model, route: next, status: initial_status(next)),
    effect.batch([
      canonical_effect(next),
      utils.set_title_effect(initial_title(next)),
      load_effect(next),
    ]),
  )
}

fn on_content(model: Model, content: String) -> #(Model, Effect(Msg)) {
  case model.route {
    route.RawHtml(..) -> render_raw_html(model, content)
    route.Markdown(..) ->
      case utils.is_full_html(content) {
        True -> render_raw_html(as_raw_html(model), content)
        False -> #(
          Model(..model, status: MarkdownReady(content)),
          effect.batch([
            lazy_effect(model, content),
            utils.set_title_effect(utils.guess_title(content)),
          ]),
        )
      }
    _ -> #(model, effect.none())
  }
}

// 有些内容解出来是整份 HTML 文档，得换页面渲染，顺便把地址改成 html 形态。
fn as_raw_html(model: Model) -> Model {
  case model.route {
    route.Markdown(src, key) -> Model(..model, route: route.RawHtml(src, key))
    _ -> model
  }
}

fn render_raw_html(model: Model, content: String) -> #(Model, Effect(Msg)) {
  #(
    Model(..model, status: RawHtmlReady(content)),
    effect.batch([
      rewrite_effect(route.to_href(model.route)),
      effect.after_paint(fn(_, _) { ffi.render_raw_html(content) }),
    ]),
  )
}

// EFFECTS ---------------------------------------------------------------------

fn hash_watch_effect() -> Effect(Msg) {
  use dispatch <- effect.from()
  window.add_event_listener("hashchange", fn(_event) { dispatch(HashChanged) })
  dispatch(HashChanged)
  Nil
}

// 地址栏统一成路径形态，v1 的 query 链接一进来就被重写。
fn canonical_effect(next: Route) -> Effect(Msg) {
  case route.is_content(next) {
    False -> effect.none()
    True ->
      case url.current_href() |> string.ends_with(route.to_href(next)) {
        True -> effect.none()
        False -> rewrite_effect(route.to_href(next))
      }
  }
}

fn rewrite_effect(href: String) -> Effect(Msg) {
  use _dispatch <- effect.from()
  url.replace_state(href)
}

fn load_effect(next: Route) -> Effect(Msg) {
  case next {
    route.Markdown(src, key) | route.RawHtml(src, key) -> {
      use dispatch <- effect.from()
      utils.await_get_content(source.wrap(src), key, fn(res) {
        dispatch(ContentLoaded(res))
      })
    }
    route.Download(src, key) ->
      download.load(source.wrap(src), key) |> effect.map(download_msg)
    _ -> effect.none()
  }
}

fn download_msg(msg: download.Msg) -> Msg {
  case msg {
    download.Progress(percent) -> DownloadProgress(percent)
    download.Loaded(res) -> DownloadLoaded(res)
  }
}

fn lazy_effect(model: Model, content: String) -> Effect(Msg) {
  case model.route {
    route.Markdown(src, key) ->
      case markdown.needs_lazy(content) {
        True ->
          markdown.load_lazy(source.wrap(src), key)
          |> effect.map(LazyLoaded)
        False -> effect.none()
      }
    _ -> effect.none()
  }
}

fn initial_status(next: Route) -> Status {
  case next {
    route.Download(..) -> DownloadState(download.Reading(0))
    _ -> Loading
  }
}

fn initial_title(next: Route) -> String {
  case next {
    route.NotFound -> "404!"
    _ -> "loading"
  }
}

// VIEW ------------------------------------------------------------------------

fn page_view(model: Model) -> Element(Msg) {
  case model.route, model.status {
    route.NotFound, _ -> fallback.view()
    route.Loading, _ -> loading.view()
    route.Download(..), Failed -> download.view(download.Failed, SaveFile)
    route.Download(..), DownloadState(state) -> download.view(state, SaveFile)
    route.RawHtml(..), _ -> element.none()
    route.Markdown(..), MarkdownReady(content) -> markdown.view(content)
    _, Failed -> fallback.view()
    _, _ -> loading.view()
  }
}

fn view(model: Model) -> Element(Msg) {
  element.fragment([
    html.head([], [
      html.meta([attribute.charset("utf-8")]),
      html.meta([
        attribute.http_equiv("X-UA-Compatible"),
        attribute.content("IE=edge"),
      ]),
      html.meta([
        attribute.name("viewport"),
        attribute.content("width=device-width, initial-scale=1.0"),
      ]),
      html.meta([
        attribute.name("apple-mobile-web-app-capable"),
        attribute.content("yes"),
      ]),
      html.meta([
        attribute.name("mobile-web-app-capable"),
        attribute.content("yes"),
      ]),
      html.meta([attribute.name("theme-color"), attribute.content("#ffffff")]),
      html.link([
        attribute.rel("icon"),
        attribute.type_("image/png"),
        attribute.href("unicorn.png"),
      ]),
      html.link([
        attribute.rel("apple-touch-icon"),
        attribute.href("unicorn.png"),
      ]),
    ]),
    html.body([], [
      html.style([], katex_css.css),
      html.style([], latin_modern_css.css),
      html.style([], global_module_css.css),
      // 名字每次加载都换，外面这层标签不注册成自定义元素，只是包一层。
      element.element(model.tag, [], [page_view(model)]),
    ]),
  ])
}

pub fn main() {
  let assert Ok(_) =
    lustre.application(init:, update:, view:)
    |> lustre.start("html", Nil)
  Nil
}