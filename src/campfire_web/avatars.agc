## The avatar of a user, `GET /users/TOKEN/avatar`: TOKEN is `user.signed_id(purpose: :avatar)` made by Rails (see
## `SignedId`), and what it names is the WebP that Rails stored for the variant `:square` of the avatar, sent as it is
## on the disk of the Disk service of Active Storage (the app makes no image: libvips does that in Rails). When Rails
## has not made the variant yet, the original image is sent with its own type. A person with no avatar at all gets
## their initials as an SVG, as upstream does for a person; upstream's own picture for a bot is not here, so a bot
## gets initials too. A token that does not verify, a user that does not exist and a file that is gone are the 404 of
## any missing page, and nothing tells which. The answer may be kept by the browser of the person for 30 minutes. The
## route needs a sign-in, as in Rails.
##
## What the database says (the initials, or the file to send and its type, or none) is kept in the cache of whole pages
## for the version of the database (`PageCache.shared_spot`), the same for everybody: a new picture, a removed one, a
## rename or any other commit is another version, so it is never older than the database. The sign-in filter reads the
## version for these paths too (`PageCache.cached?`), so a repeat costs the read of the observer, the lookup of the
## token in the memo (`SignedId.Memo`), and takes no connection of the pool.
##
## The bytes of a stored file are kept too (`Kept`), for the version of the database that they were read at: a repeat
## at that version reads nothing from the disk. A file that goes from the disk while the database still names it is
## sent until the next commit, then it is a 404. A request with `Range`, `If-Range` or `If-Modified-Since` alone, and
## a file of more than one piece, are always answered from the disk.

import Bond from "pkg/bond/bond"
import HTTP from "std/http"
import Db from "pkg/db/db"
import Avatars from "../campfire/avatars"
import Database from "../campfire/repo/database"
import PageCache from "page_cache"
import Routes from "routes"
import SignedId from "../campfire/signed_id"
import Views from "views"

# What the handler found while its connection was open. The stored file (its path and its type) is sent after it is
# closed, since a download can take long and the connection is not needed for it.
enum Answer
  Stored(String, String)
  Initials(String)
  Missing
end

## Adds the route of the avatars to `app`. `key` is `SignedId.key` of the `SECRET_KEY_BASE`, `none` without one (every
## link is then a 404), and `storage_dir` the folder of the files of Active Storage. The tokens that verified are kept
## for the app (`SignedId.Memo`), so a repeat is not checked again.
def add(
  app: Bond.App,
  pool: Database.Pool,
  pages: Optional[PageCache.Pages],
  key: Optional[Bytes],
  storage_dir: String,
) -> Bond.App
  memo = key.map do |secret| SignedId.memo(secret, SignedId.AVATAR_PURPOSE) end
  kept = kept_files(pages, KEPT_BYTES)
  app |> Bond.get(Routes.AVATAR) do |conn| show(conn, pool, pages, memo, storage_dir, kept) end
end

## The answer in the kept form `text`, `none` for a text that `encode` did not write.
def decode(text: String) -> Optional[Answer]
  if text.start_with?(STORED_MARK)
    parts = text.split("\n")
    return some(Answer.Stored(parts[2], parts[1])) if parts.size == 3
  end

  if text.start_with?(INITIALS_MARK)
    # The SVG is cut out by bytes: the marks are ASCII, and `String.slice` walks every character of a text that has a
    # non-ASCII one.
    svg = String.from_bytes(text.bytes.drop(INITIALS_MARK.bytesize))
    return some(Answer.Initials(svg.unwrap!)) if svg.ok?
  end

  return some(Answer.Missing) if text == MISSING_MARK

  none
end

## The kept form of an answer: a mark, then its parts. The type and the path of a stored file have no line break (the
## type is checked in `Avatars`, the path is made from a checked key), so the line break separates them.
def encode(answer: Answer) -> String
  case answer
    Answer.Stored(path, content_type) -> "#{STORED_MARK}\n#{content_type}\n#{path}"
    Answer.Initials(svg) -> INITIALS_MARK + svg
    Answer.Missing -> MISSING_MARK
  end
end

## The path of the picture of the user, "" when the app has no key to sign it with. It ends in `?v=` and the digits of
## `updated_at` (Rails' `fresh_user_avatar`, but with the fraction of a second, which Rails drops), so a change of the
## picture, which touches `updated_at`, is a new link and the browser does not keep the old picture for the 30 minutes
## that the answer may be kept.
def link(key: Optional[Bytes], user_id: Int, updated_at: String) -> String
  return "" if key.none?

  token = SignedId.generate(key.unwrap!, user_id, SignedId.AVATAR_PURPOSE)
  return "" if not token.ok?

  "/users/#{token.unwrap!}/avatar?v=#{Avatars.version(updated_at)}"
end

private

# `expires_in 30.minutes, stale_while_revalidate: 1.week` of the controller of Rails, but `private`: Rails
# says `public`,
# yet the route needs a sign-in, so a shared cache must not hand the picture to someone who is not signed in.
CACHE_CONTROL = "private, max-age=1800, stale-while-revalidate=604800"
SVG_TYPE = "image/svg+xml; charset=utf-8"
# The marks of the kept forms of an answer (`encode`).
STORED_MARK = "S"
INITIALS_MARK = "I\n"
MISSING_MARK = "M"
# The bytes of the avatar files kept in memory: a variant is a few KiB, so this holds thousands.
KEPT_BYTES = 8 * 1024 * 1024
# What an entry weighs besides its body: the key, the headers, the tables.
ENTRY_OVERHEAD = 512
# The key of `Kept.used` that counts the bytes.
USED = "bytes"
# The headers of a file answer that a kept one repeats, and those of its 304 (as `Bond.send_file` writes them).
REPLAYED = Set.new([
  "etag", "last-modified", "content-type", "x-content-type-options", "accept-ranges", "cache-control",
])
NOT_MODIFIED_HEADERS = Set.new(["etag", "last-modified", "content-type", "cache-control"])

# The bytes of the stored files that were sent, by path, for the version of the database they were read at, at most
# `max_bytes` in all (`used` counts them).
struct Kept
  files: ATS[String, KeptFile]
  used: ATS[String, Int]
  max_bytes: Int
end

# A file as it was sent: the version of the database, the headers of the answer that `REPLAYED` names and the body.
struct KeptFile
  version: String
  etag: String
  headers: List[HTTP.Header]
  not_modified: List[HTTP.Header]
  body: Bytes
end

# The store of the files and the version of the request ("" when it has none, which keeps nothing).
struct Files
  kept: Optional[Kept]
  version: String
end

def show(
  conn: Bond.Conn,
  pool: Database.Pool,
  pages: Optional[PageCache.Pages],
  memo: Optional[SignedId.Memo],
  storage_dir: String,
  kept: Optional[Kept],
) -> Result[Bond.Conn]
  user_id = verified(conn, memo)
  case user_id
    none -> ok(missing(conn))
    some(id) ->
      # The version is read before the database, so what is kept under it is that of the version or later.
      spot = PageCache.shared_spot(pages, PageCache.seen(conn), PageCache.AVATAR, id.to_s)
      files = Files(kept: kept, version: PageCache.seen(conn).unwrap_or(""))
      known = recalled(spot)
      return respond(conn, known.unwrap!, files) if known.some?

      answer = try Database.with_connection(pool) do |db| answer_for(db, id, storage_dir) end
      PageCache.remember(spot, encode(answer))
      respond(conn, answer, files)
  end
end

# An empty store of at most `max_bytes` of files, none without the cache of pages, which gives the version.
def kept_files(pages: Optional[PageCache.Pages], max_bytes: Int) -> Optional[Kept]
  return none if pages.none?

  files: ATS[String, KeptFile] = ATS.new()
  used: ATS[String, Int] = ATS.new()
  some(Kept(files: files, used: used, max_bytes: max_bytes))
end

# The answer kept at `spot`, if it holds one that this code wrote. Avatar entries share the page store
# (`CAMPFIRE_RESPONSE_CACHE_MB`) with the pages, and the version of the database is in their key.
def recalled(spot: Optional[PageCache.Spot]) -> Optional[Answer]
  kept = PageCache.recall(spot)
  return none if kept.none?

  decode(kept.unwrap!)
end

# The user in the token, when it was signed with the key for the purpose of an avatar and has not expired.
def verified(conn: Bond.Conn, memo: Optional[SignedId.Memo]) -> Optional[Int]
  case memo
    none -> none
    some(kept) -> SignedId.verify_kept(kept, Bond.param(conn, "id").unwrap_or(""), Time.now_ms())
  end
end

def answer_for(db: Db.Connection, user_id: Int, storage_dir: String) -> Result[Answer]
  found = try Avatars.find(db, user_id)
  case found
    none -> ok(Answer.Missing)
    some(avatar) -> ok(shown(user_id, avatar, storage_dir))
  end
end

# A stored file is sent, or a 404 when its key is no key or its file is not on the disk: a person who has an avatar
# must not be told that they have none. Initials are for a person with no avatar at all.
def shown(user_id: Int, avatar: Avatars.Avatar, storage_dir: String) -> Answer
  case avatar.file_key
    none -> Answer.Initials(Views.avatar_initials(Avatars.initials(avatar.name), Avatars.color(user_id)))
    some(key) -> stored(storage_dir, key, avatar.content_type)
  end
end

def stored(storage_dir: String, key: String, content_type: String) -> Answer
  path = Avatars.path(storage_dir, key)
  case path
    none -> Answer.Missing
    some(file) -> Answer.Stored(file, content_type)
  end
end

def respond(conn: Bond.Conn, answer: Answer, files: Files) -> Result[Bond.Conn]
  case answer
    Answer.Stored(path, content_type) -> sent(conn, path, content_type, files)
    Answer.Initials(svg) -> ok(cached(Bond.header(Bond.html(conn, 200, svg), "content-type", SVG_TYPE)))
    Answer.Missing -> ok(missing(conn))
  end
end

# The kept bytes of the file when they were read at the version of the request, else the file from the disk.
# `Bond.send_file` takes the type from the name of the file, which has none (the key), so it is set here.
def sent(conn: Bond.Conn, path: String, content_type: String, files: Files) -> Result[Bond.Conn]
  plain = replayable?(conn)
  if plain
    hit = kept_file(files, path)
    return ok(replayed(conn, hit.unwrap!)) if hit.some?
  end

  file = Bond.send_file(conn, path)
  return ok(missing(conn)) if not file.ok?

  answered = cached(Bond.header(file.unwrap!, "content-type", content_type))
  if plain and answered.status == 200 and answered.response_stream.none?
    keep(files, path, answered)
  end

  ok(answered)
end

# A request that a kept file can answer as `Bond.send_file` would: no part of the file, and no date to compare.
def replayable?(conn: Bond.Conn) -> Bool
  return false if Bond.request_header(conn, "range").ok? or Bond.request_header(conn, "if-range").ok?

  Bond.request_header(conn, "if-none-match").ok? or not Bond.request_header(conn, "if-modified-since").ok?
end

def kept_file(files: Files, path: String) -> Optional[KeptFile]
  return none if files.kept.none? or files.version.empty?

  found = files.kept.unwrap!.files.get(path)
  return none if not found.ok? or found.unwrap!.version != files.version

  some(found.unwrap!)
end

# The answer of a kept file: a 304 when `If-None-Match` names its tag, as `Bond.send_file` answers, else the bytes.
def replayed(conn: Bond.Conn, file: KeptFile) -> Bond.Conn
  tags = Bond.request_header(conn, "if-none-match")
  if tags.ok? and matches?(tags.unwrap!, file.etag)
    return with_headers(Bond.bytes(conn, 304, "".bytes), file.not_modified)
  end

  with_headers(Bond.bytes(conn, 200, file.body).with(response_length: some(file.body.size)), file.headers)
end

# The answer with `headers` in place of the headers of the same names (all of them in `REPLAYED`, in lowercase).
def with_headers(conn: Bond.Conn, headers: List[HTTP.Header]) -> Bond.Conn
  others = conn.response_headers.select do |field| not REPLAYED.include?(field.name.downcase) end
  conn.with(response_headers: List.concat(others, headers))
end

# The weak comparison of `If-None-Match` (a `W/` before a tag of the request is dropped), as Bond's private
# `matches?` of `files.agc` makes it.
def matches?(header: String, tag: String) -> Bool
  return false if tag.empty?

  header.split(",").any? do |item|
    wanted = item.strip
    if wanted.start_with?("W/")
      wanted = wanted.slice(2, wanted.length - 2)
    end

    wanted == "*" or wanted == tag
  end
end

# Keeps the answer of a file for the version of the request, unless it would take more than half of the store. When
# the bytes would pass the budget the store is emptied first, as the static files of Bond are: the files that are
# asked for again are read again once. The count can run high under concurrent misses, which only empties it early.
def keep(files: Files, path: String, answered: Bond.Conn) -> Void
  return if files.kept.none? or files.version.empty?

  store = files.kept.unwrap!
  cost = answered.response_body.size + path.bytesize + ENTRY_OVERHEAD
  return if cost > store.max_bytes / 2

  # A replaced entry (of an older version) gives its bytes back.
  before = store.files.get(path)
  freed = 0
  if before.ok?
    freed = before.unwrap!.body.size + path.bytesize + ENTRY_OVERHEAD
  end

  if store.used.add(USED, cost - freed) > store.max_bytes
    store.files.clear()
    store.used.put(USED, cost)
  end

  replayed = answered.response_headers.select do |field| REPLAYED.include?(field.name.downcase) end
  headers = replayed.map do |field| HTTP.Header(name: field.name.downcase, value: field.value) end
  tag = ""
  for field in headers
    if field.name == "etag"
      tag = field.value
    end
  end

  file = KeptFile(
    version: files.version,
    etag: tag,
    headers: headers,
    not_modified: headers.select do |field| NOT_MODIFIED_HEADERS.include?(field.name) end,
    body: answered.response_body,
  )

  store.files.put(path, file)
end

def cached(conn: Bond.Conn) -> Bond.Conn = Bond.header(conn, "cache-control", CACHE_CONTROL)

def missing(conn: Bond.Conn) -> Bond.Conn = Bond.text(conn, 404, Routes.MISSING)
