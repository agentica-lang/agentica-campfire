## The HTTP steps of the features: a small browser that talks to the app on 127.0.0.1 with the client of `std/http`.
## It keeps the cookies of the answers and sends them back (the client has no cookie jar and does not follow a
## redirect, so a step sees the 302 itself), and can add a header to every request, such as `Sec-Fetch-Site`.

import BDD from "std/bdd"
import HTTP from "std/http"
import URI from "std/uri"

## The scenario value that holds the port of the app, set when the app says where it listens.
PORT = "port"
## The first person that `the first admin exists` makes, and the steps use to sign in again.
ADMIN_EMAIL = "ana@example.com"
ADMIN_PASSWORD = "correct horse battery"
## The password of every other person that `a member ... exists` makes.
MEMBER_PASSWORD = "another long password"

## The steps that talk to the app and read its last answer.
def steps() -> List[BDD.Step]
  [
    BDD.step("I get {string}", &get),
    BDD.step("I upload to {string} the file {string} of the type {string} that holds {string}", &upload_text),
    BDD.step("I upload to {string} a PNG image named {string} of the type {string}", &upload_png),
    BDD.step("I upload to {string} a file of {int} bytes", &upload_size),
    BDD.step("I upload to {string} the file {string} of the type {string} with the bytes {string}", &upload_hex),
    BDD.step("I post to {string} the form:", &post_form),
    BDD.step("I post to {string} {int} times at once the form:", &post_form_at_once),
    BDD.step("I post {int} messages at once to {string}", &post_messages_at_once),
    BDD.step("I post to {string} the message:", &post_message),
    BDD.step("I post to {string} a message of {int} characters", &post_message_of_length),
    BDD.step("I post to {string} a message that starts with {string} and has {int} characters", &post_long_message),
    BDD.step("I post nothing to {string}", &post_nothing),
    BDD.step("I send a DELETE to {string}", &delete_to),
    BDD.step("I send a HEAD to {string}", &head_to),
    BDD.step("I send {string} to {string} the text {string}", &send_text),
    BDD.step("I send {string} to {string} a text of {int} characters", &send_text_of_length),
    BDD.step("I send {string} to {string} the text {string} with the Host {string}", &send_text_with_host),
    BDD.step("I send a PATCH to {string} the form:", &patch_form),
    BDD.step("I send a PATCH to {string} a message of {int} characters", &patch_message_of_length),
    BDD.step("I send {string} to {string} a list of {int} items with no end tags", &send_open_list),
    BDD.step("I send a PUT to {string}", &put_to),
    BDD.step("I send a PUT to {string} the form:", &put_form),
    BDD.step("I submit the form of the page that posts to {string}", &submit_page_form),
    BDD.step("I submit the join form of the page with:", &submit_join_form),
    BDD.step("I remember the join link", &remember_join_link),
    BDD.step("I get the join link that I remembered", &get_remembered_join_link),
    BDD.step("I post to the join link that I remembered the form:", &post_to_remembered_join_link),
    BDD.step("the join link of the page is not the one that I remembered", &join_link_changed),
    BDD.step("I remember the sign-in link of the page", &remember_transfer_link),
    BDD.step("I get the sign-in link that I remembered", &get_remembered_transfer_link),
    BDD.step("I send a PUT to the sign-in link that I remembered", &put_to_remembered_transfer_link),
    BDD.step("I post to the sign-in link that I remembered the form:", &post_to_remembered_transfer_link),
    BDD.step("I sign in as {string}", &sign_in_as),
    BDD.step("I remember the answer", &remember_answer),
    BDD.step("the answer is the one that I remembered", &answer_is_remembered),
    BDD.step("the answer is not the one that I remembered", &answer_is_not_remembered),
    BDD.step("the answer and its headers are the ones that I remembered", &answer_and_headers_are_remembered),
    BDD.step("the request header {string} is the header {string} of the answer", &send_header_of_answer),
    BDD.step("I remember the messages of the page", &remember_thread),
    BDD.step("the messages of the page are the ones that I remembered", &thread_is_remembered),
    BDD.step("the body contains the message of the answer that I remembered", &body_has_remembered_message),
    BDD.step("the answer came within {int} milliseconds", &answer_was_quick),
    BDD.step("the status is {int}", &status_is),
    BDD.step("the header {string} is {string}", &header_is),
    BDD.step("the header {string} contains {string}", &header_contains),
    BDD.step("the header {string} is a whole number from {int} to {int}", &header_is_number_between),
    BDD.step("the header {string} does not contain {string}", &header_lacks),
    BDD.step("each status is one of {string}", &each_status_is_one_of),
    BDD.step("at least one status is {int}", &some_status_is),
    BDD.step("exactly {int} statuses are {int}", &count_statuses),
    BDD.step("each 503 answer has the header \"retry-after\" {string}", &each_503_says_retry_after),
    BDD.step("each 503 answer has a body that contains {string}", &each_503_body_contains),
    BDD.step("the body is {string}", &body_is),
    BDD.step("the body contains {string}", &body_contains),
    BDD.step("the body does not contain {string}", &body_lacks),
    BDD.step("the body contains {string} {int} times", &body_contains_times),
    BDD.step("the body starts with {string}", &body_starts_with),
    BDD.step("the body is a WebP image", &body_is_webp),
    BDD.step("the body is a PNG image", &body_is_png),
    BDD.step("I get the stylesheet that the page links", &get_stylesheet),
    BDD.step("I get the script that the page links", &get_script),
    BDD.step("I get the logo that the page links", &get_logo),
    BDD.step("I get the dark logo that the page links", &get_dark_logo),
    BDD.step("the body has the SHA-256 that starts with the digest in the name of the file", &body_has_digest),
    BDD.step("the body ends with {string}", &body_ends_with),
    BDD.step("the body shows {string} before {string}", &body_shows_before),
    BDD.step("the browser has no cookies", &forget_cookies),
    BDD.step("the browser saves a copy of its cookies", &save_cookies),
    BDD.step("the browser restores its saved cookies", &restore_cookies),
    BDD.step("the browser has the cookie {string} with the value {string}", &set_cookie),
    BDD.step("the request header {string} is {string}", &set_header),
    BDD.step("the request header {string} is the origin of the site", &set_header_to_origin),
  ]
end

## A new session: the browser forgets its cookies and signs in through the form, as a person does. The first admin has
## its own password and the members that `a member ... exists` makes share another.
def sign_in_as(ctx: BDD.Context, args: List[String]) -> BDD.Context
  password = MEMBER_PASSWORD
  if args[0] == ADMIN_EMAIL
    password = ADMIN_PASSWORD
  end

  form = URI.encode_www_form([
    URI.Pair(name: "email_address", value: args[0]),
    URI.Pair(name: "password", value: password),
  ])

  made = send(forget_cookies(ctx, []), "POST", "/session", form)
  BDD.assert(made, last_reply(made).status == 302, "signing in as #{args[0]} answered #{last_reply(made).status}")
end

## The port that the app listens on.
def port_of(ctx: BDD.Context) -> Int = JSON.int(BDD.get(ctx, PORT).unwrap!).unwrap!

## The `Cookie` header of the browser as it is now, "" when it has no cookies: what a WebSocket of the same person sends.
def cookie_header(ctx: BDD.Context) -> String
  state = browser(ctx)
  pairs = state.cookies.keys.map do |name| "#{name}=#{state.cookies.get(name, "")}" end
  pairs.join("; ")
end

## The body of the answer that `I remember the answer` kept.
def remembered_body(ctx: BDD.Context) -> String = JSON.decode(BDD.get(ctx, REMEMBERED).unwrap!, Reply).unwrap!.body

## A header of the last answer of the app, "" when it has none.
def last_header(ctx: BDD.Context, name: String) -> String = last_reply(ctx).headers.get(name.downcase, "")

## The last answer of the app, for the steps that read its body.
def last_body(ctx: BDD.Context) -> String = last_reply(ctx).body

## Gets `args[0]`, a path, with the cookies of the browser.
def get(ctx: BDD.Context, args: List[String]) -> BDD.Context = send(ctx, "GET", args[0], "")

## Posts `body`, a form that a step encoded, to `path`.
def post(ctx: BDD.Context, path: String, body: String) -> BDD.Context = send(ctx, "POST", path, body)

## Posts `body`, a JSON document, to `path`, as the script of the pages does with `fetch`.
def post_json(ctx: BDD.Context, path: String, body: String) -> BDD.Context
  send_bytes(ctx, "POST", path, body.bytes, "application/json")
end

## The status of the last answer of the app.
def last_status(ctx: BDD.Context) -> Int = last_reply(ctx).status

## Posts `body` to `path` `count` times in parallel with the browser as it is, and keeps the statuses (see
## `I post to {string} {int} times at once the form:`).
def post_at_once(ctx: BDD.Context, path: String, body: String, count: Int) -> BDD.Context
  port = port_of(ctx)
  state = browser(ctx)
  attempts = (1..count).to_a
  answers = Task.map(attempts, count, ALL_AT_ONCE_MS) do |_| post_answer(port, state, path, body) end
  keep_answers(ctx, answers)
end

## Whether the body of the last answer is, byte for byte, the file at `path`.
def body_is_file(ctx: BDD.Context, path: String) -> BDD.Context
  reply = last_reply(ctx)
  expected = File.sha256(path)
  return BDD.assert(ctx, false, "cannot read #{path}: #{expected.message}") if not expected.ok?

  same = reply.sha256 == OpenSSL.Digest.hexencode(expected.unwrap!)
  BDD.assert(ctx, same, "the body (#{reply.size} bytes) is not the file #{path}")
end

## A request of any method with its whole answer, on a connection of its own (`std/http` has no client of any
## method since Agentica 0.40). The body of a POST, PUT or PATCH goes through `HTTP.upload`, which also returns the
## answer of a server that refuses it before reading it all; `max_body_bytes` bounds that answer.
def request(
  method: String,
  url: String,
  body: Bytes,
  headers: List[HTTP.Header],
  max_body_bytes: Int,
) -> Result[HTTP.Response]
  options = HTTP.ClientOptions(max_body_bytes: max_body_bytes)
  if not body.empty? and UPLOAD_METHODS.include?(method)
    pieces: Channel[Bytes] = Channel.new(1)
    try pieces.send(body, READ_MS)
    return HTTP.upload(method, url, pieces, body.size, headers, options)
  end

  stream = try HTTP.open(method, url, body, headers, options)
  received: List[Bytes] = []
  while true
    case stream.body.recv(READ_MS)
      ok(piece) -> received = received.push(piece)
      error(_) -> break
    end
  end

  case Task.await(stream.done, READ_MS)
    Await.Done(ended) -> try ended
    Await.TimedOut ->
      Task.cancel(stream.done)
      return error("the body did not end in #{READ_MS} ms")
  end

  ok(HTTP.Response(status: stream.status, headers: stream.headers, body: Bytes.concat(received)))
end

private

REPLY = "reply"
REMEMBERED = "remembered_reply"
THREAD = "remembered_thread"
# The messages of a room page: from the start of the thread to the form that posts (which holds an id that every page
# draws anew, so the whole page differs from one answer to the next).
THREAD_START = "<div class=\"thread\">"
THREAD_END = "<form method=\"post\" action=\"/rooms/"
JOIN_LINK = "join_link"
TRANSFER_LINK = "transfer_link"
STATUSES = "statuses"
ALL_AT_ONCE_MS = 60_000
RAW_MS = 5_000
RAW_CHUNK = 65_536
BROWSER = "browser"
FORM_TYPE = "application/x-www-form-urlencoded"
# A WebP file starts with `RIFF`, four bytes of size and `WEBP`: 12 bytes.
HEAD_BYTES = 12
ASSET_PREFIXES = ["campfire-", "logo-"]
WEBP_MAGIC_START = "52494646"
WEBP_MAGIC_END = "57454250"
PNG_MAGIC = "89504e470d0a1a0a"
# A PNG of one pixel, whole.
PIXEL_PNG = (
  "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d4944415478da636460f85f0f0002870180eb47" +
  "ba920000000049454e44ae426082"
)
UPLOAD_BOUNDARY = "campfire-spec-boundary"
CLIENT_MAX_BODY = 4_194_304
READ_MS = 30_000
UPLOAD_METHODS = ["POST", "PUT", "PATCH"]

# `body` is the text of the body ("" for one that is not UTF-8), so `size`, `sha256` (hex) and `head` (the first
# bytes in hex) say what a binary body is. `path` is what was asked for.
struct Reply
  status: Int
  headers: Map[String, String]
  body: String
  elapsed_ms: Int
  path: String
  size: Int
  sha256: String
  head: String
end

# What a parallel request answered: the status, the `Retry-After` header ("" when it has none) and the body.
struct Answer
  status: Int
  retry_after: String
  body: String
end

struct Answers
  values: List[Answer]
end

# `saved` is the copy that `the browser saves a copy of its cookies` makes.
struct Browser
  cookies: Map[String, String]
  saved: Map[String, String]
  headers: Map[String, String]
end

## Posts `args[0]` messages to the room path `args[1]` in parallel, each with a body and a `client_message_id` of its
## own, and keeps the statuses.
def post_messages_at_once(ctx: BDD.Context, args: List[String]) -> BDD.Context
  port = port_of(ctx)
  state = browser(ctx)
  count = args[0].to_i!
  answers = Task.map((1..count).to_a, count, ALL_AT_ONCE_MS) do |n|
    form = URI.encode_www_form([
      URI.Pair(name: "message[body]", value: "burst #{n}"),
      URI.Pair(name: "message[client_message_id]", value: "burst-#{n}"),
    ])

    post_answer(port, state, args[1], form)
  end

  keep_answers(ctx, answers)
end

# The statuses of the parallel requests, for the steps that read them. A request that did not get an answer at all
# fails the step.
def keep_answers(ctx: BDD.Context, answers: List[Result[Answer]]) -> BDD.Context
  failed = answers.select do |answer| not answer.ok? end
  return BDD.assert(ctx, false, "a request failed: #{failed[0].message}") if not failed.empty?

  BDD.set(ctx, STATUSES, JSON.from(Answers(values: answers.map do |answer| answer.unwrap! end)))
end

# The table has one field per row: its name, then its value.
def post_form(ctx: BDD.Context, args: List[String]) -> BDD.Context
  pairs = BDD.table(ctx).map do |row| URI.Pair(name: row[0], value: row[1]) end
  send(ctx, "POST", args[0], URI.encode_www_form(pairs))
end

# The doc string as `message[body]`, for a text of several lines.
def post_message(ctx: BDD.Context, args: List[String]) -> BDD.Context
  send(ctx, "POST", args[0], URI.encode_www_form([URI.Pair(name: "message[body]", value: BDD.doc_string(ctx))]))
end

# A `body` of `args[1]` letters, for the limit on the size of a message.
def post_message_of_length(ctx: BDD.Context, args: List[String]) -> BDD.Context
  text = List.repeat("x", args[1].to_i!).join("")
  send(ctx, "POST", args[0], URI.encode_www_form([URI.Pair(name: "message[body]", value: text)]))
end

# A `body` that starts with `args[1]` and is padded with letters to `args[2]` characters.
def post_long_message(ctx: BDD.Context, args: List[String]) -> BDD.Context
  padding = List.repeat("x", args[2].to_i! - args[1].length).join("")
  send(ctx, "POST", args[0], URI.encode_www_form([URI.Pair(name: "message[body]", value: args[1] + padding)]))
end

# The form of the page that was just got, found by the `action` that it names, and posted to that action as the page
# wrote it: a form that the page does not have fails the step, so the page is what makes the post possible.
def submit_page_form(ctx: BDD.Context, args: List[String]) -> BDD.Context
  marker = "<form method=\"post\" action=\"#{args[0]}\">"
  page = last_reply(ctx).body
  return BDD.assert(ctx, false, "the page has no form that posts to #{args[0]}: #{page}") if not page.include?(marker)

  send(ctx, "POST", args[0], "")
end

# The form of the join page, whose action holds the code that the page was got with: the fields of the table are posted
# to the action that the page names.
def submit_join_form(ctx: BDD.Context, args: List[String]) -> BDD.Context
  action = text_after(last_reply(ctx).body, "<form method=\"post\" action=\"", "\"")
  if action.none? or not action.unwrap!.start_with?("/join/")
    return BDD.assert(ctx, false, "the page has no join form: #{last_reply(ctx).body}")
  end

  pairs = BDD.table(ctx).map do |row| URI.Pair(name: row[0], value: row[1]) end
  send(ctx, "POST", action.unwrap!, URI.encode_www_form(pairs))
end

# The path of the join link that the page shows (an administrator's people page), whatever address it starts with.
def join_link_of(ctx: BDD.Context) -> Optional[String]
  link = text_after(last_reply(ctx).body, "<code id=\"join-link\">", "<")
  return none if link.none?

  start = link.unwrap!.index_of("/join/")
  return none if start.none?

  some(link.unwrap!.slice(start.unwrap!, link.unwrap!.length - start.unwrap!))
end

def remember_join_link(ctx: BDD.Context, args: List[String]) -> BDD.Context
  path = join_link_of(ctx)
  return BDD.assert(ctx, false, "the page has no join link: #{last_reply(ctx).body}") if path.none?

  BDD.set(ctx, JOIN_LINK, JSON.from(path.unwrap!))
end

def remembered_join_link(ctx: BDD.Context) -> String = JSON.string(BDD.get(ctx, JOIN_LINK).unwrap!).unwrap!

def get_remembered_join_link(ctx: BDD.Context, args: List[String]) -> BDD.Context
  send(ctx, "GET", remembered_join_link(ctx), "")
end

def post_to_remembered_join_link(ctx: BDD.Context, args: List[String]) -> BDD.Context
  pairs = BDD.table(ctx).map do |row| URI.Pair(name: row[0], value: row[1]) end
  send(ctx, "POST", remembered_join_link(ctx), URI.encode_www_form(pairs))
end

# The path of the sign-in link in the box of the page that made it.
def remember_transfer_link(ctx: BDD.Context, args: List[String]) -> BDD.Context
  link = text_after(last_reply(ctx).body, "id=\"session_transfer_url\" type=\"text\" value=\"", "\"")
  start = link.unwrap_or("").index_of("/session/transfers/")
  return BDD.assert(ctx, false, "the page has no sign-in link: #{last_reply(ctx).body}") if start.none?

  path = link.unwrap!.slice(start.unwrap!, link.unwrap!.length - start.unwrap!)
  BDD.set(ctx, TRANSFER_LINK, JSON.from(path))
end

def remembered_transfer_link(ctx: BDD.Context) -> String = JSON.string(BDD.get(ctx, TRANSFER_LINK).unwrap!).unwrap!

def get_remembered_transfer_link(ctx: BDD.Context, args: List[String]) -> BDD.Context
  send(ctx, "GET", remembered_transfer_link(ctx), "")
end

def put_to_remembered_transfer_link(ctx: BDD.Context, args: List[String]) -> BDD.Context
  send(ctx, "PUT", remembered_transfer_link(ctx), "")
end

def post_to_remembered_transfer_link(ctx: BDD.Context, args: List[String]) -> BDD.Context
  pairs = BDD.table(ctx).map do |row| URI.Pair(name: row[0], value: row[1]) end
  send(ctx, "POST", remembered_transfer_link(ctx), URI.encode_www_form(pairs))
end

def join_link_changed(ctx: BDD.Context, args: List[String]) -> BDD.Context
  path = join_link_of(ctx)
  BDD.assert(
    ctx,
    path.some? and path.unwrap! != remembered_join_link(ctx),
    "the join link of the page is #{path}, the remembered one is #{remembered_join_link(ctx)}",
  )
end

# The text of `text` between the first `start` and the next `stop` after it.
def text_after(text: String, start: String, stop: String) -> Optional[String]
  at = text.index_of(start)
  return none if at.none?

  rest = text.slice(at.unwrap! + start.length, text.length - at.unwrap! - start.length)
  end_at = rest.index_of(stop)
  return none if end_at.none?

  some(rest.slice(0, end_at.unwrap!))
end

def post_nothing(ctx: BDD.Context, args: List[String]) -> BDD.Context = send(ctx, "POST", args[0], "")

# The methods that a browser form cannot send: PATCH with the fields of the table, or a message body of
# `args[1]` letters.
def patch_form(ctx: BDD.Context, args: List[String]) -> BDD.Context
  pairs = BDD.table(ctx).map do |row| URI.Pair(name: row[0], value: row[1]) end
  send(ctx, "PATCH", args[0], URI.encode_www_form(pairs))
end

def patch_message_of_length(ctx: BDD.Context, args: List[String]) -> BDD.Context
  text = List.repeat("x", args[1].to_i!).join("")
  send(ctx, "PATCH", args[0], URI.encode_www_form([URI.Pair(name: "message[body]", value: text)]))
end

# PUT with the fields of the table, as the page of the sidebar setting is saved by a client that sends it.
def put_form(ctx: BDD.Context, args: List[String]) -> BDD.Context
  pairs = BDD.table(ctx).map do |row| URI.Pair(name: row[0], value: row[1]) end
  send(ctx, "PUT", args[0], URI.encode_www_form(pairs))
end

# A method that the path does not take, with no body.
def put_to(ctx: BDD.Context, args: List[String]) -> BDD.Context = send(ctx, "PUT", args[0], "")

# The raw body of a client that is not a browser, as `curl -d` sends it: the text itself, with the type of a form (the
# step `the request header "content-type"` changes the type). The messages API of the bots reads it.
def send_text(ctx: BDD.Context, args: List[String]) -> BDD.Context = send(ctx, args[0], args[1], args[2])

# The same request over a raw socket, with the `Host` as written: the client of `std/http` sets its own, so it cannot
# send one that is not a host. The answer is read to the end (`Connection: close`).
def send_text_with_host(ctx: BDD.Context, args: List[String]) -> BDD.Context
  made = raw_request(port_of(ctx), args[0], args[1], args[2], args[3])
  return BDD.assert(ctx, false, "#{args[0]} #{args[1]} failed: #{made.message}") if not made.ok?

  BDD.set(ctx, REPLY, JSON.from(made.unwrap!))
end

def raw_request(port: Int, method: String, path: String, body: String, host: String) -> Result[Reply]
  socket = try TCP.connect("127.0.0.1", port, RAW_MS)
  head = (
    "#{method} #{path} HTTP/1.1\r\nHost: #{host}\r\nConnection: close\r\nContent-Type: #{FORM_TYPE}\r\n" +
    "Content-Length: #{body.bytes.size}\r\n\r\n"
  )

  sent = TCP.send_bytes(socket, head.bytes + body.bytes, RAW_MS)
  received = read_all(socket, sent.ok?)
  TCP.close(socket)
  try sent
  reply_of_text(received, path)
end

# Everything the socket sends until it closes, or until it stops for `RAW_MS`.
def read_all(socket: TCP.Socket, sent: Bool) -> Bytes
  parts: List[Bytes] = []
  while sent
    chunk = TCP.recv_bytes(socket, RAW_CHUNK, RAW_MS)
    break if not chunk.ok? or chunk.unwrap!.empty?

    parts = parts.push(chunk.unwrap!)
  end

  Bytes.concat(parts)
end

def reply_of_text(received: Bytes, path: String) -> Result[Reply]
  text = String.from_bytes(received).unwrap_or("")
  at = text.index_of("\r\n\r\n")
  return error("no answer") if at.none?

  lines = text.slice(0, at.unwrap!).split("\r\n")
  fields = lines[0].split(" ")
  status: Result[Int] = error("the status line is #{lines[0].inspect}")
  if fields.size > 1
    status = fields[1].to_i
  end

  return error("the status line is #{lines[0].inspect}") if not status.ok?

  headers: Map[String, String] = {}
  for line in lines.drop(1)
    colon = line.index_of(":").unwrap_or(-1)
    if colon > 0
      headers = headers.put(line.slice(0, colon).downcase, line.slice(colon + 1, line.length - colon - 1).strip)
    end
  end

  body = text.slice(at.unwrap! + 4, text.length - at.unwrap! - 4)
  ok(
    Reply(
      status: status.unwrap!,
      headers: headers,
      body: body,
      elapsed_ms: 0,
      path: path,
      size: body.bytes.size,
      sha256: OpenSSL.Digest.sha256_hexdigest(body.bytes),
      head: "",
    ),
  )
end

def send_text_of_length(ctx: BDD.Context, args: List[String]) -> BDD.Context
  send(ctx, args[0], args[1], List.repeat("x", args[2].to_i!).join(""))
end

# A `<ul>` of `args[2]` items, each `<li>x` with no end tag, as the body.
def send_open_list(ctx: BDD.Context, args: List[String]) -> BDD.Context
  send(ctx, args[0], args[1], "<ul>" + List.repeat("<li>x", args[2].to_i!).join("") + "</ul>")
end

# The method that a browser form cannot send, with no body.
def head_to(ctx: BDD.Context, args: List[String]) -> BDD.Context = send(ctx, "HEAD", args[0], "")

def delete_to(ctx: BDD.Context, args: List[String]) -> BDD.Context = send(ctx, "DELETE", args[0], "")

def send(ctx: BDD.Context, method: String, path: String, body: String) -> BDD.Context
  send_bytes(ctx, method, path, body.bytes, FORM_TYPE)
end

def send_bytes(ctx: BDD.Context, method: String, path: String, body: Bytes, content_type: String) -> BDD.Context
  state = browser(ctx)
  started = Time.monotonic_ms()
  response = perform_bytes(port_of(ctx), state, method, path, body, content_type)
  elapsed = Time.monotonic_ms() - started
  return BDD.assert(ctx, false, "#{method} #{path} failed: #{response.message}") if not response.ok?

  kept = state.with(cookies: cookies_after(state.cookies, response.unwrap!))
  reply = reply_of(response.unwrap!, elapsed, path)
  BDD.set(BDD.set(ctx, REPLY, JSON.from(reply)), BROWSER, JSON.from(kept))
end

# The same form, sent `args[1]` times in parallel by the browser as it is. The statuses are kept for the steps that
# read them; the answers themselves (and their cookies) are not, since each request is its own.
def post_form_at_once(ctx: BDD.Context, args: List[String]) -> BDD.Context
  pairs = BDD.table(ctx).map do |row| URI.Pair(name: row[0], value: row[1]) end
  post_at_once(ctx, args[0], URI.encode_www_form(pairs), args[1].to_i!)
end

def post_answer(port: Int, state: Browser, path: String, body: String) -> Result[Answer]
  response = try perform(port, state, "POST", path, body)
  retries = HTTP.header_values(response.headers, "retry-after")
  text = String.from_bytes(response.body).unwrap_or("")
  ok(Answer(status: response.status, retry_after: retries.join(","), body: text))
end

def perform(port: Int, state: Browser, method: String, path: String, body: String) -> Result[HTTP.Response]
  perform_bytes(port, state, method, path, body.bytes, FORM_TYPE)
end

def perform_bytes(
  port: Int,
  state: Browser,
  method: String,
  path: String,
  body: Bytes,
  content_type: String,
) -> Result[HTTP.Response]
  headers = state.headers.keys.map do |name| HTTP.Header(name: name, value: state.headers.get(name, "")) end
  if not state.cookies.empty?
    pairs = state.cookies.keys.map do |name| "#{name}=#{state.cookies.get(name, "")}" end
    headers = headers.push(HTTP.Header(name: "cookie", value: pairs.join("; ")))
  end

  if (method == "POST" or method == "PATCH" or method == "PUT") and not state.headers.key?("content-type")
    headers = headers.push(HTTP.Header(name: "content-type", value: content_type))
  end

  # The bodies of the uploads are larger than the client's default of 1 MiB.
  request(method, "http://127.0.0.1:#{port}#{path}", body, headers, CLIENT_MAX_BODY)
end

# A `Set-Cookie` with an empty value, or `Max-Age=0`, deletes the cookie, as a browser does.
def cookies_after(cookies: Map[String, String], response: HTTP.Response) -> Map[String, String]
  lines = HTTP.header_values(response.headers, "set-cookie")
  lines.reduce(cookies) do |kept, line| apply_set_cookie(kept, line) end
end

def apply_set_cookie(cookies: Map[String, String], line: String) -> Map[String, String]
  parts = line.split(";").map do |part| part.strip end
  at = parts[0].index_of("=").unwrap_or(-1)
  return cookies if at < 1

  name = parts[0].slice(0, at)
  value = parts[0].slice(at + 1, parts[0].length - at - 1)
  return cookies.delete(name) if value.empty? or parts.include?("Max-Age=0")

  cookies.put(name, value)
end

def reply_of(response: HTTP.Response, elapsed_ms: Int, path: String) -> Reply
  start: Map[String, String] = {}
  headers = response.headers.reduce(start) do |acc, header| acc.put(header.name.downcase, header.value) end
  body = String.from_bytes(response.body).unwrap_or("")
  Reply(
    status: response.status,
    headers: headers,
    body: body,
    elapsed_ms: elapsed_ms,
    path: path,
    size: response.body.size,
    sha256: OpenSSL.Digest.sha256_hexdigest(response.body),
    head: OpenSSL.Digest.hexencode(response.body.take(HEAD_BYTES)),
  )
end

def last_reply(ctx: BDD.Context) -> Reply = JSON.decode(BDD.get(ctx, REPLY).unwrap!, Reply).unwrap!

def browser(ctx: BDD.Context) -> Browser
  empty = Browser(cookies: {}, saved: {}, headers: {})
  stored = BDD.get(ctx, BROWSER)
  return empty if not stored.ok?

  JSON.decode(stored.unwrap!, Browser).unwrap_or(empty)
end

def forget_cookies(ctx: BDD.Context, args: List[String]) -> BDD.Context
  BDD.set(ctx, BROWSER, JSON.from(browser(ctx).with(cookies: {})))
end

def save_cookies(ctx: BDD.Context, args: List[String]) -> BDD.Context
  state = browser(ctx)
  BDD.set(ctx, BROWSER, JSON.from(state.with(saved: state.cookies)))
end

def restore_cookies(ctx: BDD.Context, args: List[String]) -> BDD.Context
  state = browser(ctx)
  BDD.set(ctx, BROWSER, JSON.from(state.with(cookies: state.saved)))
end

def set_cookie(ctx: BDD.Context, args: List[String]) -> BDD.Context
  state = browser(ctx)
  BDD.set(ctx, BROWSER, JSON.from(state.with(cookies: state.cookies.put(args[0], args[1]))))
end

def set_header(ctx: BDD.Context, args: List[String]) -> BDD.Context
  state = browser(ctx)
  BDD.set(ctx, BROWSER, JSON.from(state.with(headers: state.headers.put(args[0].downcase, args[1]))))
end

# What a browser sends on a post to its own page over plain HTTP: the `Origin` of the address it is on (the specs'
# client sets `Host` to the same `127.0.0.1:PORT`) and no `Sec-Fetch-Site`.
def set_header_to_origin(ctx: BDD.Context, args: List[String]) -> BDD.Context
  set_header(ctx, [args[0], "http://127.0.0.1:#{port_of(ctx)}"])
end

def remember_answer(ctx: BDD.Context, args: List[String]) -> BDD.Context
  BDD.set(ctx, REMEMBERED, JSON.from(last_reply(ctx)))
end

# The status and the body, which is what a visitor sees: the page of a reset request must not tell an email that has
# an account from one that has none.
def answer_is_remembered(ctx: BDD.Context, args: List[String]) -> BDD.Context
  before = JSON.decode(BDD.get(ctx, REMEMBERED).unwrap!, Reply).unwrap!
  now = last_reply(ctx)
  BDD.assert(ctx, before.status == now.status and before.body == now.body, "the answers differ: #{now.body}")
end

# The same status, bytes and headers, but the `Date`, which the server writes for each answer: a file that is kept in
# memory must answer as the one read from the disk.
def answer_and_headers_are_remembered(ctx: BDD.Context, args: List[String]) -> BDD.Context
  before = JSON.decode(BDD.get(ctx, REMEMBERED).unwrap!, Reply).unwrap!
  now = last_reply(ctx)
  ctx = BDD.assert(ctx, before.status == now.status and before.sha256 == now.sha256, "the answers differ")
  BDD.assert(
    ctx,
    before.headers.delete("date") == now.headers.delete("date"),
    "#{now.headers} is not #{before.headers}",
  )
end

# A page that is made again draws a new id for its form, so a page that was kept and one that was made differ.
def answer_is_not_remembered(ctx: BDD.Context, args: List[String]) -> BDD.Context
  before = JSON.decode(BDD.get(ctx, REMEMBERED).unwrap!, Reply).unwrap!
  BDD.assert(ctx, before.body != last_reply(ctx).body, "the answer is the one that was remembered")
end

# What a browser does with a validator: it sends the `ETag` of the answer back as `If-None-Match`.
def send_header_of_answer(ctx: BDD.Context, args: List[String]) -> BDD.Context
  value = last_reply(ctx).headers.get(args[1].downcase, "")
  return BDD.assert(ctx, false, "the answer has no header #{args[1]}: #{last_reply(ctx).headers}") if value.empty?

  set_header(ctx, [args[0], value])
end

# The Turbo Stream that a post answered carries the message in its `<template>`; the page that reads the same message
# back must write the same markup, the time and the author included.
def body_has_remembered_message(ctx: BDD.Context, args: List[String]) -> BDD.Context
  before = JSON.decode(BDD.get(ctx, REMEMBERED).unwrap!, Reply).unwrap!
  message = text_after(before.body, "<template>", "</template>")
  return BDD.assert(ctx, false, "the remembered answer has no template: #{before.body}") if message.none?

  body = last_reply(ctx).body
  BDD.assert(ctx, body.include?(message.unwrap!), "the message #{message.unwrap!} is not in #{body}")
end

def remember_thread(ctx: BDD.Context, args: List[String]) -> BDD.Context
  thread = text_after(last_reply(ctx).body, THREAD_START, THREAD_END)
  return BDD.assert(ctx, false, "the page has no thread of messages: #{last_reply(ctx).body}") if thread.none?

  BDD.set(ctx, THREAD, JSON.from(thread.unwrap!))
end

def thread_is_remembered(ctx: BDD.Context, args: List[String]) -> BDD.Context
  before = JSON.string(BDD.get(ctx, THREAD).unwrap!).unwrap!
  now = text_after(last_reply(ctx).body, THREAD_START, THREAD_END)
  BDD.assert(ctx, now == some(before), "the messages differ: #{now.unwrap_or("none")} and #{before}")
end

def answer_was_quick(ctx: BDD.Context, args: List[String]) -> BDD.Context
  reply = last_reply(ctx)
  BDD.assert(ctx, reply.elapsed_ms < args[0].to_i!, "the answer took #{reply.elapsed_ms} milliseconds")
end

def status_is(ctx: BDD.Context, args: List[String]) -> BDD.Context
  reply = last_reply(ctx)
  BDD.assert(ctx, reply.status == args[0].to_i!, "the status is #{reply.status}")
end

def header_is(ctx: BDD.Context, args: List[String]) -> BDD.Context
  reply = last_reply(ctx)
  BDD.assert(ctx, reply.headers.get(args[0].downcase, "") == args[1], "the headers are #{reply.headers}")
end

def header_is_number_between(ctx: BDD.Context, args: List[String]) -> BDD.Context
  value = last_reply(ctx).headers.get(args[0].downcase, "")
  number = value.to_i
  BDD.assert(
    ctx,
    number.ok? and number.unwrap! >= args[1].to_i! and number.unwrap! <= args[2].to_i!,
    "the header #{args[0]} is #{value.inspect}, not a number from #{args[1]} to #{args[2]}",
  )
end

def header_contains(ctx: BDD.Context, args: List[String]) -> BDD.Context
  reply = last_reply(ctx)
  value = reply.headers.get(args[0].downcase, "")
  BDD.assert(ctx, value.include?(args[1]), "the header #{args[0]} is #{value.inspect}")
end

def body_is(ctx: BDD.Context, args: List[String]) -> BDD.Context
  reply = last_reply(ctx)
  BDD.assert(ctx, reply.body == args[0], "the body is #{reply.body}")
end

def body_contains(ctx: BDD.Context, args: List[String]) -> BDD.Context
  reply = last_reply(ctx)
  BDD.assert(ctx, reply.body.include?(args[0]), "the body is #{reply.body}")
end

def body_lacks(ctx: BDD.Context, args: List[String]) -> BDD.Context
  reply = last_reply(ctx)
  BDD.assert(ctx, not reply.body.include?(args[0]), "the body is #{reply.body}")
end

def body_contains_times(ctx: BDD.Context, args: List[String]) -> BDD.Context
  body = last_reply(ctx).body
  found = body.split(args[0]).size - 1
  BDD.assert(ctx, found == args[1].to_i!, "the body has #{found} of #{args[0]}: #{body}")
end

def body_starts_with(ctx: BDD.Context, args: List[String]) -> BDD.Context
  body = last_reply(ctx).body
  BDD.assert(ctx, body.start_with?(args[0]), "the body is #{body}")
end

# The end of the text without the white space after it, as the benchmark reads it.
def body_ends_with(ctx: BDD.Context, args: List[String]) -> BDD.Context
  body = last_reply(ctx).body
  BDD.assert(ctx, body.strip.end_with?(args[0]), "the body is #{body}")
end

def body_is_webp(ctx: BDD.Context, args: List[String]) -> BDD.Context
  head = last_reply(ctx).head
  is_webp = head.length == HEAD_BYTES * 2 and head.start_with?(WEBP_MAGIC_START) and head.end_with?(WEBP_MAGIC_END)
  BDD.assert(ctx, is_webp, "the body starts with the bytes #{head}, not those of a WebP")
end

def body_is_png(ctx: BDD.Context, args: List[String]) -> BDD.Context
  head = last_reply(ctx).head
  BDD.assert(ctx, head.start_with?(PNG_MAGIC), "the body starts with the bytes #{head}, not those of a PNG")
end

# The link that the page of the last answer has to its stylesheet, as the benchmark reads it: `href="/assets/....css"`.
def stylesheet_link(ctx: BDD.Context) -> Optional[String]
  text_after(last_reply(ctx).body, "<link rel=\"stylesheet\" href=\"", "\"")
end

def get_stylesheet(ctx: BDD.Context, args: List[String]) -> BDD.Context
  link = stylesheet_link(ctx)
  return BDD.assert(ctx, false, "the page has no link to a stylesheet: #{last_reply(ctx).body}") if link.none?

  send(ctx, "GET", link.unwrap!, "")
end

# The script that the room page links, a fingerprinted file of the assets folder like the stylesheet.
def get_script(ctx: BDD.Context, args: List[String]) -> BDD.Context
  link = text_after(last_reply(ctx).body, "<script src=\"", "\"")
  return BDD.assert(ctx, false, "the page has no script: #{last_reply(ctx).body}") if link.none?

  send(ctx, "GET", link.unwrap!, "")
end

# The logo of a page with no sidebar: the `<img>` of its `<picture>`, and the dark `<source>` before it.
def get_logo(ctx: BDD.Context, args: List[String]) -> BDD.Context
  get_linked(ctx, "<img src=\"", "the page has no logo")
end

def get_dark_logo(ctx: BDD.Context, args: List[String]) -> BDD.Context
  get_linked(ctx, "<source media=\"(prefers-color-scheme: dark)\" srcset=\"", "the page has no dark logo")
end

def get_linked(ctx: BDD.Context, start: String, missing: String) -> BDD.Context
  link = text_after(last_reply(ctx).body, start, "\"")
  return BDD.assert(ctx, false, "#{missing}: #{last_reply(ctx).body}") if link.none?

  send(ctx, "GET", link.unwrap!, "")
end

# `campfire-DIGEST.css` or `.js`, `logo-DIGEST.webp`, `logo-dark-DIGEST.webp`: the digest is what is between the
# last `-`
# and the extension, and has to be the start of the SHA-256 of the file that the name stands for.
def body_has_digest(ctx: BDD.Context, args: List[String]) -> BDD.Context
  reply = last_reply(ctx)
  name = reply.path.split("/").last
  dash = name.split("-").last
  extension = ".#{dash.split(".").last}"
  digest = dash.slice(0, dash.length - extension.length)
  fingerprinted = ASSET_PREFIXES.any? do |prefix| name.start_with?(prefix) end
  BDD.assert(
    ctx,
    not digest.empty? and fingerprinted and reply.sha256.start_with?(digest),
    "the name #{name} does not hold the start of the SHA-256 of its body, #{reply.sha256}",
  )
end

def body_shows_before(ctx: BDD.Context, args: List[String]) -> BDD.Context
  body = last_reply(ctx).body
  first = body.index_of(args[0])
  second = body.index_of(args[1])
  BDD.assert(ctx, first.some? and second.some? and first.unwrap! < second.unwrap!, "the body is #{body}")
end

def header_lacks(ctx: BDD.Context, args: List[String]) -> BDD.Context
  value = last_reply(ctx).headers.get(args[0].downcase, "")
  BDD.assert(ctx, not value.include?(args[1]), "the header #{args[0]} is #{value.inspect}")
end

def answers_of(ctx: BDD.Context) -> List[Answer] = JSON.decode(BDD.get(ctx, STATUSES).unwrap!, Answers).unwrap!.values

def statuses_of(ctx: BDD.Context) -> List[Int] = answers_of(ctx).map do |answer| answer.status end

# `args[0]` is a list of statuses separated by commas, such as "302, 503".
def each_status_is_one_of(ctx: BDD.Context, args: List[String]) -> BDD.Context
  allowed = args[0].split(",").map do |text| text.strip.to_i! end
  statuses = statuses_of(ctx)
  stray = statuses.select do |status| not allowed.include?(status) end
  BDD.assert(ctx, stray.empty?, "the statuses are #{statuses}, and only #{allowed} may be")
end

def some_status_is(ctx: BDD.Context, args: List[String]) -> BDD.Context
  statuses = statuses_of(ctx)
  BDD.assert(ctx, statuses.include?(args[0].to_i!), "the statuses are #{statuses}")
end

def count_statuses(ctx: BDD.Context, args: List[String]) -> BDD.Context
  statuses = statuses_of(ctx)
  found = statuses.select do |status| status == args[1].to_i! end
  BDD.assert(ctx, found.size == args[0].to_i!, "the statuses are #{statuses}")
end

def each_503_body_contains(ctx: BDD.Context, args: List[String]) -> BDD.Context
  refused = answers_of(ctx).select do |answer| answer.status == 503 end
  wrong = refused.select do |answer| not answer.body.include?(args[0]) end
  BDD.assert(ctx, not refused.empty? and wrong.empty?, "the 503 answers are #{refused.size}, #{wrong.size} lack it")
end

def each_503_says_retry_after(ctx: BDD.Context, args: List[String]) -> BDD.Context
  refused = answers_of(ctx).select do |answer| answer.status == 503 end
  wrong = refused.select do |answer| answer.retry_after != args[0] end
  seen = wrong.map do |answer| answer.retry_after end
  BDD.assert(ctx, wrong.empty?, "a 503 has the retry-after #{seen}, not #{args[0].inspect}")
end

# A file posted as Rails' uploader posts it: a `multipart/form-data` form with the file in `message[attachment]`, its
# name and the type that the client says.
def upload_text(ctx: BDD.Context, args: List[String]) -> BDD.Context
  upload(ctx, args[0], args[1], args[2], args[3].bytes)
end

def upload_png(ctx: BDD.Context, args: List[String]) -> BDD.Context
  upload(ctx, args[0], args[1], args[2], OpenSSL.Digest.hexdecode(PIXEL_PNG).unwrap!)
end

# The bytes are written in hex, so a scenario can give the header of an image or a video.
def upload_hex(ctx: BDD.Context, args: List[String]) -> BDD.Context
  upload(ctx, args[0], args[1], args[2], OpenSSL.Digest.hexdecode(args[3]).unwrap!)
end

def upload_size(ctx: BDD.Context, args: List[String]) -> BDD.Context
  size = args[1].to_i!
  kilobyte = List.repeat("x", 1024).join("").bytes
  pieces = List.repeat(kilobyte, size / 1024).push(List.repeat("x", size % 1024).join("").bytes)
  upload(ctx, args[0], "big.bin", "application/octet-stream", Bytes.concat(pieces))
end

def upload(ctx: BDD.Context, path: String, filename: String, content_type: String, content: Bytes) -> BDD.Context
  head = (
    "--#{UPLOAD_BOUNDARY}\r\nContent-Disposition: form-data; name=\"message[attachment]\"; filename=\"#{filename}\"\r\n" +
    "Content-Type: #{content_type}\r\n\r\n"
  )

  body = Bytes.concat([head.bytes, content, "\r\n--#{UPLOAD_BOUNDARY}--\r\n".bytes])
  send_bytes(ctx, "POST", path, body, "multipart/form-data; boundary=#{UPLOAD_BOUNDARY}")
end
