## The passkeys of the people (`passkeys`) and the open WebAuthn ceremonies (`passkey_challenges`), app-only tables like
## the password resets: a database that Rails made gets them through `Migrations.extensions`, so the statements do
## nothing when the tables are there.
##
## A passkey row holds the JSON of the `webauthn` package (the public key and the signature counter), the credential ID
## that a sign-in finds it by (unique: a registration that brings a known ID is refused), and the user handle that the
## authenticator keeps, a random one per person. A challenge is the server-side state of
## one ceremony, bound to the session that registers (or the browser that signs in) by the hash of a secret that only
## that session has; it is taken once (`delete ... returning`) and works until `expires_at`. No cascade, as in Rails:
## a user is never deleted, and a deactivation, a ban or a password reset deletes both (`Passkeys.forget`).

import Migrate from "pkg/db/migrate"
import Rails from "../rails"

## Migration 16: create passkeys.
def migration() -> Migrate.Migration = Migrate.sql(16, "create passkeys", statements())

## The statements of the migration, which do nothing when the tables are there.
def statements() -> List[String]
  [
    passkeys(),
    "create index if not exists passkeys_user_id on passkeys (user_id)",
    passkey_challenges(),
    "create index if not exists passkey_challenges_expires_at on passkey_challenges (expires_at)",
  ]
end

private

def passkeys() -> String
  <<~SQL
    create table if not exists passkeys (
      id integer primary key autoincrement,
      user_id integer not null references users (id),
      name text not null,
      credential_id text not null unique,
      user_handle text not null,
      passkey text not null,
      last_used_at text,
      created_at text not null default (#{Rails.NOW}),
      updated_at text not null default (#{Rails.NOW})
    )
  SQL
end

def passkey_challenges() -> String
  <<~SQL
    create table if not exists passkey_challenges (
      id integer primary key autoincrement,
      binding text not null unique,
      user_id integer references users (id),
      name text not null default '',
      user_handle text not null default '',
      state text not null,
      expires_at text not null
    )
  SQL
end
