import ffi/ffi
import gleam/bit_array
import gleam/dynamic/decode
import gleam/fetch
import gleam/http/request
import gleam/http/response.{type Response}
import gleam/int
import gleam/javascript/promise
import gleam/json
import gleam/list
import gleam/option
import gleam/result
import gleam/string
import gleam/uri
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/element/svg
import lustre/event
import plinth/browser/document
import plinth/browser/element as dom_element
import plinth/browser/file
import plinth/browser/location
import plinth/browser/window
import plinth/javascript/console
import styles/modules/download_module_css as css
import utils

pub type BoxedFile {
  BoxedFile(filename: String, base64_data: String)
}

pub type State {
  Reading(percent: Int)
  Ready(file: BoxedFile)
  Saved
  Failed
}

pub type Msg {
  Progress(Int)
  Loaded(Result(BoxedFile, Nil))
}

// 先把密文拉下来解出 JSON，文件名只从这份 JSON 里来。
pub fn load(src: String, key: String) -> Effect(Msg) {
  use dispatch <- effect.from()
  let download_promise =
    fetch_with_progress(src, fn(percent) { dispatch(Progress(percent)) })

  let _async = {
    use res <- promise.await(download_promise)
    case res {
      Ok(data) -> decode_payload(data, key, dispatch)
      Error(Nil) -> dispatch(Loaded(Error(Nil)))
    }
    promise.resolve(Nil)
  }
  Nil
}

// 流式拉取并按百分比回报进度。src 是站内相对路径，先拼成绝对地址。
fn fetch_with_progress(
  src: String,
  on_progress: fn(Int) -> Nil,
) -> promise.Promise(Result(BitArray, Nil)) {
  case build_request(src) {
    Error(_) -> promise.resolve(Error(Nil))
    Ok(req) ->
      req
      |> fetch.send
      |> promise.await(fn(res) {
        case res {
          Ok(response) if response.status == 200 ->
            read_response(response, on_progress)
          _ -> promise.resolve(Error(Nil))
        }
      })
  }
}

fn build_request(src: String) -> Result(request.Request(String), Nil) {
  use parsed <- result.try(uri.parse(absolute_url(src)))
  request.from_uri(parsed)
}

fn absolute_url(src: String) -> String {
  let current = window.self() |> window.location
  let dir =
    current
    |> location.pathname
    |> string.split("/")
    |> list.reverse
    |> list.drop(1)
    |> list.reverse
    |> string.join("/")
  location.origin(current) <> dir <> "/" <> src
}

fn read_response(
  response: Response(fetch.FetchBody),
  on_progress: fn(Int) -> Nil,
) -> promise.Promise(Result(BitArray, Nil)) {
  case fetch.stream_body(response) {
    Error(_) -> promise.resolve(Error(Nil))
    Ok(reader) ->
      read_chunks(reader, content_length(response), 0, [], on_progress)
  }
}

fn content_length(response: Response(fetch.FetchBody)) -> Int {
  response.headers
  |> list.find(fn(header) { header.0 == "content-length" })
  |> result.map(fn(header) { header.1 |> int.parse |> result.unwrap(0) })
  |> result.unwrap(0)
}

fn read_chunks(
  reader: fetch.BodyReader,
  total: Int,
  loaded: Int,
  chunks: List(BitArray),
  on_progress: fn(Int) -> Nil,
) -> promise.Promise(Result(BitArray, Nil)) {
  use res <- promise.await(fetch.read_chunk(reader))
  case res {
    Error(_) -> promise.resolve(Error(Nil))
    Ok(option.None) ->
      promise.resolve(Ok(bit_array.concat(list.reverse(chunks))))
    Ok(option.Some(chunk)) -> {
      let loaded = loaded + bit_array.byte_size(chunk)
      case total > 0 {
        True -> on_progress(loaded * 100 / total)
        False -> Nil
      }
      read_chunks(reader, total, loaded, [chunk, ..chunks], on_progress)
    }
  }
}

fn decode_payload(data: BitArray, key: String, dispatch: fn(Msg) -> Nil) {
  let url =
    file.new(data, "data.png")
    |> file.create_object_url()

  utils.await_get_content(url, key, fn(res) {
    case res {
      Ok(text) -> dispatch(Loaded(parse_payload(text)))
      Error(_) -> dispatch(Loaded(Error(Nil)))
    }
  })
}

fn parse_payload(text: String) -> Result(BoxedFile, Nil) {
  let decoder = {
    use filename <- decode.field("filename", decode.string)
    use base64_data <- decode.field("data", decode.string)
    decode.success(BoxedFile(filename, base64_data))
  }
  case json.parse(text, decoder) {
    Ok(boxed_file) -> Ok(boxed_file)
    Error(err) -> {
      console.log(err)
      Error(Nil)
    }
  }
}

pub fn save(boxed: BoxedFile) -> Bool {
  case boxed {
    BoxedFile(filename, base64_data) ->
      case bit_array.base64_decode(base64_data) {
        Ok(data) -> {
          let data_url =
            file.new(data, filename)
            |> file.create_object_url()
          let a = document.create_element("a")
          dom_element.set_attribute(a, "href", data_url)
          dom_element.set_attribute(a, "download", filename)
          dom_element.set_attribute(a, "style", "display: none")
          ffi.dom_click(a)
          True
        }
        Error(_) -> False
      }
  }
}

fn btn_text(str: String) -> Element(message) {
  html.span([attr.class(css.btn_text)], [html.text(str)])
}

fn download_svg() -> Element(message) {
  svg.svg(
    [
      attr.attribute("xmlns", svg.namespace),
      attr.attribute("viewBox", "0 -960 960 960"),
    ],
    [
      svg.path([
        attr.attribute(
          "d",
          "M480-320 280-520l56-58 104 104v-326h80v326l104-104 56 58-200 200ZM240-160q-33 0-56.5-23.5T160-240v-120h80v120h480v-120h80v120q0 33-23.5 56.5T720-160H240Z",
        ),
      ]),
    ],
  )
}

fn complete_svg() -> Element(message) {
  svg.svg(
    [
      attr.attribute("viewBox", "0 -960 960 960"),
      attr.attribute("xmlns", svg.namespace),
    ],
    [
      svg.path([
        attr.attribute(
          "d",
          "M382-320 155-547l57-57 170 170 366-366 57 57-423 423ZM200-160v-80h560v80H200Z",
        ),
      ]),
    ],
  )
}

fn failed_svg() -> Element(message) {
  svg.svg(
    [
      attr.attribute("viewBox", "0 -960 960 960"),
      attr.attribute("xmlns", svg.namespace),
    ],
    [
      svg.path([
        attr.attribute(
          "d",
          "M480-280q17 0 28.5-11.5T520-320q0-17-11.5-28.5T480-360q-17 0-28.5 11.5T440-320q0 17 11.5 28.5T480-280Zm-40-160h80v-240h-80v240Zm40 360q-83 0-156-31.5T197-197q-54-54-85.5-127T80-480q0-83 31.5-156T197-763q54-54 127-85.5T480-880q83 0 156 31.5T763-763q54 54 85.5 127T880-480q0 83-31.5 156T763-197q-54 54-127 85.5T480-80Zm0-80q134 0 227-93t93-227q0-134-93-227t-227-93q-134 0-227 93t-93 227q0 134 93 227t227 93Zm0-320Z",
        ),
      ]),
    ],
  )
}

fn button_view(state: State, on_click: message) -> Element(message) {
  let disabled = case state {
    Ready(_) -> False
    _ -> True
  }

  html.button(
    [
      attr.class(css.download_btn),
      attr.disabled(disabled),
      event.on_click(on_click),
    ],
    [
      html.div(
        [
          attr.class(
            css.progress_layer
            <> {
              case state {
                Failed -> " " <> css.failed
                Saved -> " " <> css.complete
                _ -> ""
              }
            },
          ),
          attr.style("width", {
            case state {
              Reading(percent) -> int.to_string(percent) <> "%"
              _ -> "100%"
            }
          }),
        ],
        [],
      ),
      {
        case state {
          Reading(percent) -> btn_text(int.to_string(percent) <> "%")
          Ready(_) -> element.fragment([download_svg(), btn_text("Download")])
          Saved -> element.fragment([complete_svg(), btn_text("Complete!")])
          Failed -> element.fragment([failed_svg(), btn_text("Failed")])
        }
      },
    ],
  )
}

pub fn view(state: State, on_click: message) -> Element(message) {
  let name = case state {
    Ready(file) -> file.filename
    _ -> ""
  }

  element.fragment([
    html.style([], css.css),
    html.div([attr.class(css.container)], [
      html.div([attr.class(css.file_card)], [
        html.div([attr.class(css.file_name)], [html.text(name)]),
        button_view(state, on_click),
      ]),
    ]),
  ])
}
