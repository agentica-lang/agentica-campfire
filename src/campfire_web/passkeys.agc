## The web side of the passkeys of a person: the start and the finish of adding one from the profile, which the script
## calls with `fetch` and which answer JSON, and the removal of one, a form of the profile. They need a sign-in (they
## are not in `AuthWeb.PUBLIC_PATHS`), and only the person's own are reached: another user's are a 404. Without a
## relying party (`CAMPFIRE_BASE_URL` unset, or an IP address) the routes are not added, so every path is the 404 of
## the app. Adding a passkey needs the current password, as a new password does: tried at most `CHALLENGE_ATTEMPTS`
## times in `CHALLENGE_WINDOW_MS` per person, counted in the table that the profile counts in, and checked in a hashing
## slot. The answers are private (no-store).
##
## The sign-in with a passkey is public (`AuthWeb.PUBLIC_PATHS`): its options are bound to a random value that the
## start keeps in the session cookie of the browser, and its finish counts in the table of the password sign-in (per
## address), then starts the same session that a password does. The starts are counted on their own, more loosely
## (`SIGN_IN_STARTS` per address), since a sign-in page that offers the passkeys asks for options when it loads.

import Bond from "pkg/bond/bond"
import Webauthn from "pkg/webauthn/webauthn"
import Auth from "../campfire/auth"
import AuthWeb from "auth"
import Blocks from "blocks"
import Database from "../campfire/repo/database"
import Failure from "failure"
import Passkeys from "../campfire/passkeys"
import Profiles from "../campfire/profiles"
import RateLimit from "../campfire/rate_limit"
import Routes from "routes"
import Slots from "../campfire/slots"
import {Config} from "../campfire/config"

## A person may try their current password this many times in this long, here and on the profile together (Rails' `rate_limit`
## of the sign-in).
CHALLENGE_ATTEMPTS = 10
CHALLENGE_WINDOW_MS = 180_000
## A browser may start this many passkey sign-ins from one address in `CHALLENGE_WINDOW_MS`.
SIGN_IN_STARTS = 30

## The relying party of `config`, `none` when passkeys are off.
def relying_party(config: Config) -> Optional[Webauthn.RelyingParty]
  Passkeys.relying_party(config.base_url, Auth.ACCOUNT_NAME)
end

## Adds the routes of the passkeys of the profile to `app` when `config` has a relying party. `slots` bounds the hashing
## with the sign-in and the profile, `attempts` is the profile's count of tries of the current password, and `sign_ins`
## the password sign-in's count of posts per address.
def add(
  app: Bond.App,
  config: Config,
  pool: Database.Pool,
  slots: ATS[String, Int],
  attempts: ATS[String, Int],
  sign_ins: ATS[String, Int],
) -> Bond.App
  found = relying_party(config)
  return app if found.none?

  env = Env(
    rp: found.unwrap!,
    config: config,
    pool: pool,
    slots: slots,
    attempts: attempts,
    sign_ins: sign_ins,
    starts: RateLimit.new(),
  )

  on_post_options = Blocks.handler do |conn| start(conn, env) end
  on_post_passkeys = Blocks.handler do |conn| finish(conn, env) end
  on_post_passkey = Blocks.handler do |conn| post_passkey(conn, env) end
  on_post_sign_in_options = Blocks.handler do |conn| start_sign_in(conn, env) end
  on_post_sign_in = Blocks.handler do |conn| finish_sign_in(conn, env) end

  app
    |> Bond.post(Routes.PASSKEY_OPTIONS, on_post_options)
    |> Bond.post(Routes.PASSKEYS, on_post_passkeys)
    |> Bond.post(Routes.PASSKEY, on_post_passkey)
    |> Bond.post(Routes.SESSION_PASSKEY_OPTIONS, on_post_sign_in_options)
    |> Bond.post(Routes.SESSION_PASSKEY, on_post_sign_in)
    |> Bond.delete(Routes.PASSKEY) do |conn| remove(conn, env) end
end

private

FIELD_NAME = "name"
FIELD_CHALLENGE = "password_challenge"
TOO_MANY = "Too many attempts, try again later"
CHALLENGE_PROBLEM = "Enter your current password to add a passkey"
NOT_ADDED = "The passkey was not added. Try again."
ME = "me"
JSON_TYPE = "application/json"
NOT_SIGNED_IN = "That passkey did not sign you in. Try again, or use your password."
SECRET_KEY = "passkey_sign_in"

struct Env
  rp: Webauthn.RelyingParty
  config: Config
  pool: Database.Pool
  slots: ATS[String, Int]
  attempts: ATS[String, Int]
  sign_ins: ATS[String, Int]
  starts: ATS[String, Int]
end

# Checks the name, then the current password (counted, in a hashing slot), then starts the ceremony.
def start(conn: Bond.Conn, env: Env) -> Result[Bond.Conn]
  person = try own_person(conn)
  return ok(not_found(conn)) if person.none?

  user = person.unwrap!
  name = try Bond.form(conn, FIELD_NAME)
  current = try Bond.form(conn, FIELD_CHALLENGE)
  problem = Passkeys.name_problem(name)
  return ok(refused(conn, 422, problem)) if problem != ""

  key = "user:#{user.id}"
  wait = RateLimit.hit(env.attempts, key, Time.monotonic_ms(), CHALLENGE_ATTEMPTS, CHALLENGE_WINDOW_MS)
  return ok(Bond.header(refused(conn, 429, TOO_MANY), "retry-after", wait.to_s)) if wait > 0

  if not Slots.take?(env.slots, AuthWeb.MAX_HASHES)
    return ok(Bond.header(refused(conn, 503, Failure.BUSY), "retry-after", Failure.RETRY_AFTER_SECONDS))
  end

  checked = Database.with_connection(env.pool) do |db|
    Profiles.challenge_ok?(db, user.id, current, env.config.bcrypt_library)
  end

  Slots.release(env.slots)
  return ok(refused(conn, 422, CHALLENGE_PROBLEM)) if not try checked

  token = AuthWeb.session_token(conn)
  options = try Database.with_connection(env.pool) do |db|
    Passkeys.start_registration(db, env.rp, user.id, name, token)
  end

  case options
    none -> ok(not_found(conn))
    some(json) -> ok(json_text(conn, json))
  end
end

# The credential of the browser, against the challenge of this session.
def finish(conn: Bond.Conn, env: Env) -> Result[Bond.Conn]
  person = try own_person(conn)
  return ok(not_found(conn)) if person.none?

  credential = try Bond.body_text(conn)
  token = AuthWeb.session_token(conn)
  added = try Database.with_connection(env.pool) do |db|
    Passkeys.finish_registration(db, env.rp, person.unwrap!.id, token, credential)
  end

  case added
    Passkeys.Added.Added -> ok(answer(conn, 201, "location", Routes.profile_path()))
    _ -> ok(refused(conn, 422, NOT_ADDED))
  end
end

# A new random value of this browser binds the options to it.
def start_sign_in(conn: Bond.Conn, env: Env) -> Result[Bond.Conn]
  wait = RateLimit.hit(env.starts, conn.remote_addr, Time.monotonic_ms(), SIGN_IN_STARTS, CHALLENGE_WINDOW_MS)
  return ok(Bond.header(refused(conn, 429, TOO_MANY), "retry-after", wait.to_s)) if wait > 0

  # One secret per browser, so a new start replaces its row instead of adding one.
  secret = Bond.get_session(conn, SECRET_KEY).unwrap_or("")
  if secret.empty?
    secret = OpenSSL.Random.hex(32)
  end

  options = try Database.with_connection(env.pool) do |db| Passkeys.start_sign_in(db, env.rp, secret) end
  ok(json_text(Bond.set_session(conn, SECRET_KEY, secret), options))
end

# Counted with the password sign-in before anything is read. The session row is the one of a password sign-in.
def finish_sign_in(conn: Bond.Conn, env: Env) -> Result[Bond.Conn]
  now = Time.monotonic_ms()
  wait = RateLimit.hit(env.sign_ins, conn.remote_addr, now, AuthWeb.SIGN_IN_ATTEMPTS, AuthWeb.SIGN_IN_WINDOW_MS)
  return ok(Bond.header(refused(conn, 429, TOO_MANY), "retry-after", wait.to_s)) if wait > 0

  secret = Bond.get_session(conn, SECRET_KEY).unwrap_or("")
  return ok(refused(conn, 422, NOT_SIGNED_IN)) if secret.empty?

  credential = try Bond.body_text(conn)
  agent = Bond.request_header(conn, "user-agent").unwrap_or("")
  token = try Database.with_connection(env.pool) do |db|
    person = try Passkeys.finish_sign_in(db, env.rp, secret, credential)
    case person
      some(id) -> Auth.open_session(db, id, agent, conn.remote_addr)
      none -> ok(none)
    end
  end

  case token
    some(value) -> ok(answer(AuthWeb.start_session(conn, value), 200, "location", Routes.HOME))
    none -> ok(refused(conn, 422, NOT_SIGNED_IN))
  end
end

# The button of the profile: a `POST` with `_method` set to `delete`; any other is a 405 that lists the methods.
def post_passkey(conn: Bond.Conn, env: Env) -> Result[Bond.Conn]
  method = try AuthWeb.form_method(conn)
  if method != Routes.METHOD_DELETE
    return ok(Bond.header(Bond.text(conn, 405, "method not allowed"), "allow", Routes.PASSKEY_ALLOW))
  end

  remove(conn, env)
end

def remove(conn: Bond.Conn, env: Env) -> Result[Bond.Conn]
  person = try own_person(conn)
  return ok(not_found(conn)) if person.none?

  id = Bond.param(conn, "passkey").unwrap_or("").to_i
  return ok(not_found(conn)) if not id.ok?

  removed = try Database.with_connection(env.pool) do |db| Passkeys.remove(db, person.unwrap!.id, id.unwrap!) end
  return ok(not_found(conn)) if not removed

  ok(Bond.redirect(conn, Routes.profile_path()))
end

# The person who is signed in, when `:id` is theirs (`me` or their id); `none` for another user's path, and without a
# session token, to which a challenge is bound.
def own_person(conn: Bond.Conn) -> Result[Optional[Auth.User]]
  user = try AuthWeb.assigned_user(conn)
  return ok(none) if user.none?

  id = Bond.param(conn, "id").unwrap_or("")
  return ok(none) if AuthWeb.session_token(conn).empty?
  return ok(none) if id != ME and id != "#{user.unwrap!.id}"

  ok(user)
end

def json_text(conn: Bond.Conn, json: String) -> Bond.Conn
  AuthWeb.private_page(Bond.header(Bond.text(conn, 200, json), "content-type", JSON_TYPE))
end

def not_found(conn: Bond.Conn) -> Bond.Conn = Bond.text(conn, 404, Routes.MISSING)

def refused(conn: Bond.Conn, status: Int, message: String) -> Bond.Conn = answer(conn, status, "error", message)

def answer(conn: Bond.Conn, status: Int, key: String, value: String) -> Bond.Conn
  AuthWeb.private_page(Bond.json(conn, status, JSON.from({key: JSON.from(value)})))
end
