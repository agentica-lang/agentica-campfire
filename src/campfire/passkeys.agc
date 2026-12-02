## Passkeys (WebAuthn) over the `passkeys` and `passkey_challenges` tables and the `webauthn` package: a person adds a
## passkey from their profile, lists and deletes theirs, and signs in with one. These functions take an open connection
## and never see a request. A ceremony is two calls: the start stores its state as a challenge row bound to a secret of
## the caller (the hash of the session token, or of a random value of the browser that signs in), and the finish takes
## that row once, so a challenge is never used twice, and only by the caller that started it. Passkeys are discoverable
## (a resident key), so a sign-in needs no email.

import Db from "pkg/db/db"
import Webauthn from "pkg/webauthn/webauthn"
import Rails from "repo/rails"
import {int_of, text_of} from "repo/rows"

## The longest name of a passkey, in characters.
MAX_NAME_LENGTH = 50
## A ceremony must finish within this time of its start.
CHALLENGE_SECONDS = 300
NAME_PROBLEM = "Name the passkey (at most #{MAX_NAME_LENGTH} characters)"

## A passkey as the profile lists it.
struct Listed
  id: Int
  name: String
  created_at: String
  last_used_at: String
end

## How a registration ended: `Added`; `Expired` when no challenge of this session works (none, used, too old, or of
## another person); `Refused` when the package refused the credential (a wrong origin, RP or challenge, no user
## verification, a malformed answer) or the credential ID is someone's already; `Gone` when the person is no longer
## active.
enum Added
  Added
  Expired
  Refused
  Gone
end

## The relying party of the app: its id is the host of `base_url` and its origin `base_url` itself. `none` without a
## base url, or when the host is not a domain (WebAuthn needs one): an IP address, or a last label that is empty or
## starts with a digit, which browsers read as an IPv4 number, or a host that is not ASCII (it would need punycode).
## Passkeys are then off.
def relying_party(base_url: String, name: String) -> Optional[Webauthn.RelyingParty]
  return none if base_url.empty?

  marker = base_url.index_of("://").unwrap_or(-1)
  return none if marker < 0

  authority = base_url.slice(marker + 3, base_url.length - marker - 3)
  return none if authority.start_with?("[")

  host = authority.split(":")[0].downcase
  return none if host.bytes.size != host.length or not domain?(host)

  some(Webauthn.RelyingParty(id: host, origin: base_url, name: name))
end

## What is wrong with a name for a passkey, or "".
def name_problem(name: String) -> String
  return NAME_PROBLEM if name.strip.empty? or name.strip.length > MAX_NAME_LENGTH

  ""
end

## The passkeys of `user_id`, oldest first.
def list(conn: Db.Connection, user_id: Int) -> Result[List[Listed]]
  rows = try Db.query(
    conn,
    "select id, name, created_at, coalesce(last_used_at, '') as last_used_at from passkeys where user_id = ? " +
    "order by id",
    [Db.Value.Int(user_id)],
  )

  ok(
    rows.map do |row|
      Listed(
        id: int_of(row, "id"),
        name: text_of(row, "name"),
        created_at: text_of(row, "created_at"),
        last_used_at: text_of(row, "last_used_at"),
      )
    end,
  )
end

## Starts adding a passkey named `name` for the active person `user_id`: the options JSON for
## `navigator.credentials.create`, or `none` when the person is not an active person (a bot has no profile). The
## state is kept under the hash of the session `token`, replacing a ceremony that the same session had started. The
## authenticator is asked for a resident key and user verification, and the person's passkeys are excluded, so one
## authenticator does not register twice. The name is checked by the caller (`name_problem`).
def start_registration(
  conn: Db.Connection,
  rp: Webauthn.RelyingParty,
  user_id: Int,
  name: String,
  token: String,
) -> Result[Optional[String]]
  people = try Db.query(
    conn,
    "select name, email_address from users where id = ? and status = #{Rails.ACTIVE} and role <> #{Rails.BOT}",
    [Db.Value.Int(user_id)],
  )

  return ok(none) if people.empty?

  stored = try Db.query(
    conn,
    "select user_handle, passkey from passkeys where user_id = ? order by id",
    [Db.Value.Int(user_id)],
  )

  handle = OpenSSL.Random.uuid()
  if not stored.empty?
    handle = text_of(stored[0], "user_handle")
  end

  start = try Webauthn.start_registration(
    rp,
    handle,
    text_of(people[0], "email_address"),
    text_of(people[0], "name"),
    stored.map do |row| text_of(row, "passkey") end,
    resident_key: Webauthn.ResidentKey.Required,
  )

  try keep_challenge(conn, session_binding(token), some(user_id), name.strip, handle, start.state_json)
  ok(some(start.options_json))
end

## Finishes adding the passkey of the challenge of the session `token` for `user_id` with the browser's credential
## JSON. The challenge is taken first, whatever comes after, so it works once.
def finish_registration(
  conn: Db.Connection,
  rp: Webauthn.RelyingParty,
  user_id: Int,
  token: String,
  credential_json: String,
) -> Result[Added]
  taken = try take_challenge(conn, session_binding(token))
  return ok(Added.Expired) if taken.none? or taken.unwrap!.user_id != user_id

  challenge = taken.unwrap!

  made = Webauthn.finish_registration(rp, credential_json, challenge.state)
  return ok(Added.Refused) if not made.ok?

  passkey = made.unwrap!
  credential_id = try Webauthn.credential_id(passkey)
  Db.transaction(conn) do |tx| insert_passkey(tx, user_id, token, challenge, credential_id, passkey) end
end

## Starts a sign-in with any passkey of the app (discoverable, no email): the options JSON for
## `navigator.credentials.get`. The state is kept under the hash of `secret`, a random value that only the browser
## has (the caller keeps one per browser), replacing a sign-in that the same browser had started.
def start_sign_in(conn: Db.Connection, rp: Webauthn.RelyingParty, secret: String) -> Result[String]
  start = try Webauthn.start_discoverable_authentication(rp)
  try keep_challenge(conn, sign_in_binding(secret), none, "", "", start.state_json)
  ok(start.options_json)
end

## Finishes the sign-in of the challenge of `secret` with the browser's assertion JSON: the id of the person whose
## passkey signed it, or `none`. The passkey is found by its credential ID, only for an active person who is not a bot,
## and the assertion is checked against the user handle stored with it, never the one that the browser claims. The
## new signature counter is stored, only over the passkey that was read, so two sign-ins with one assertion cannot
## both pass.
def finish_sign_in(
  conn: Db.Connection,
  rp: Webauthn.RelyingParty,
  secret: String,
  credential_json: String,
) -> Result[Optional[Int]]
  taken = try take_challenge(conn, sign_in_binding(secret))
  return ok(none) if taken.none? or taken.unwrap!.user_id != 0

  identity = Webauthn.identify_discoverable_authentication(credential_json)
  return ok(none) if not identity.ok?

  rows = try Db.query(
    conn,
    "select passkeys.id, user_id, user_handle, passkey from passkeys join users on users.id = passkeys.user_id " +
    "where credential_id = ? and users.status = #{Rails.ACTIVE} and users.role <> #{Rails.BOT}",
    [Db.Value.Text(identity.unwrap!.credential_id)],
  )

  return ok(none) if rows.empty?

  row = rows[0]
  stored = text_of(row, "passkey")
  outcome = Webauthn.finish_discoverable_authentication(
    rp,
    credential_json,
    taken.unwrap!.state,
    text_of(row, "user_handle"),
    stored,
  )

  return ok(none) if not outcome.ok?

  passkey = stored
  if outcome.unwrap!.needs_update
    passkey = try Webauthn.update_passkey(stored, outcome.unwrap!)
  end

  used = try Db.execute(
    conn,
    "update passkeys set passkey = ?, last_used_at = #{Rails.NOW}, updated_at = #{Rails.NOW} where id = ? and " +
    "passkey = ?",
    [Db.Value.Text(passkey), Db.Value.Int(int_of(row, "id")), Db.Value.Text(stored)],
  )

  return ok(none) if used == 0

  ok(some(int_of(row, "user_id")))
end

## Deletes every passkey and challenge of `user_id`: a deactivation, a ban and a password reset do, so a passkey added
## by someone who had the password does not outlive the way back in.
def forget(tx: Db.Connection, user_id: Int) -> Result[Void]
  try Db.execute(tx, "delete from passkeys where user_id = ?", [Db.Value.Int(user_id)])
  try Db.execute(tx, "delete from passkey_challenges where user_id = ?", [Db.Value.Int(user_id)])
  ok()
end

## Deletes the passkey `id` of `user_id`; false when the person has no such passkey (another person's is not theirs).
def remove(conn: Db.Connection, user_id: Int, id: Int) -> Result[Bool]
  deleted = try Db.execute(
    conn,
    "delete from passkeys where id = ? and user_id = ?",
    [Db.Value.Int(id), Db.Value.Int(user_id)],
  )

  ok(deleted > 0)
end

private

EXPIRES = "strftime('#{Rails.STAMP}', 'now', '+#{CHALLENGE_SECONDS} seconds')"

# A challenge as `take_challenge` gives it back.
struct Challenge
  user_id: Int
  name: String
  user_handle: String
  state: String
end

# The binding of a challenge to the session with this token: its hash, so the table holds no token.
def session_binding(token: String) -> String = "session:#{OpenSSL.Digest.sha256_hexdigest(token.bytes)}"

# The binding of a sign-in challenge to the browser with this secret.
def sign_in_binding(secret: String) -> String = "sign-in:#{OpenSSL.Digest.sha256_hexdigest(secret.bytes)}"

# A top-level label never starts with a digit, and one that does makes the host an IPv4 address for a browser.
def domain?(host: String) -> Bool
  labels = host.split(".")
  last = labels[labels.size - 1]
  not last.empty? and not "0123456789".include?(last.slice(0, 1))
end

# Stores a challenge under `binding`, replacing one there, and sweeps the challenges that no longer work.
def keep_challenge(
  conn: Db.Connection,
  binding: String,
  user_id: Optional[Int],
  name: String,
  handle: String,
  state: String,
) -> Result[Void]
  owner = case user_id
    some(id) -> Db.Value.Int(id)
    none -> Db.Value.Null
  end

  Db.transaction(conn) do |tx|
    try Db.execute(
      tx,
      "delete from passkey_challenges where binding = ? or expires_at <= #{Rails.NOW}",
      [Db.Value.Text(binding)],
    )

    try Db.execute(
      tx,
      "insert into passkey_challenges (binding, user_id, name, user_handle, state, expires_at) " +
      "values (?, ?, ?, ?, ?, #{EXPIRES})",
      [Db.Value.Text(binding), owner, Db.Value.Text(name), Db.Value.Text(handle), Db.Value.Text(state)],
    )

    ok()
  end
end

# The challenge under `binding` that still works, deleted in the same statement so that two finishes cannot both
# take it.
def take_challenge(conn: Db.Connection, binding: String) -> Result[Optional[Challenge]]
  rows = try Db.query(
    conn,
    "delete from passkey_challenges where binding = ? returning coalesce(user_id, 0) as user_id, name, " +
    "user_handle, state, expires_at > #{Rails.NOW} as live",
    [Db.Value.Text(binding)],
  )

  return ok(none) if rows.empty? or int_of(rows[0], "live") != 1

  row = rows[0]
  ok(
    some(
      Challenge(
        user_id: int_of(row, "user_id"),
        name: text_of(row, "name"),
        user_handle: text_of(row, "user_handle"),
        state: text_of(row, "state"),
      ),
    ),
  )
end

# The insert reads `status` itself, so a person deactivated since the start gets no passkey; a known credential ID is
# refused, whoever has it. The session that started must still be there: a password reset that ends it while the
# package checks the credential leaves no passkey behind.
def insert_passkey(
  tx: Db.Connection,
  user_id: Int,
  token: String,
  challenge: Challenge,
  credential_id: String,
  passkey: String,
) -> Result[Added]
  known = try Db.query(tx, "select 1 from passkeys where credential_id = ?", [Db.Value.Text(credential_id)])
  return ok(Added.Refused) if not known.empty?

  inserted = try Db.execute(
    tx,
    "insert into passkeys (user_id, name, credential_id, user_handle, passkey, created_at, updated_at) " +
    "select id, ?, ?, ?, ?, #{Rails.NOW}, #{Rails.NOW} from users where id = ? and status = #{Rails.ACTIVE} " +
    "and exists (select 1 from sessions where token = ? and user_id = users.id)",
    [
      Db.Value.Text(challenge.name),
      Db.Value.Text(credential_id),
      Db.Value.Text(challenge.user_handle),
      Db.Value.Text(passkey),
      Db.Value.Int(user_id),
      Db.Value.Text(token),
    ],
  )

  return ok(Added.Gone) if inserted == 0

  ok(Added.Added)
end
