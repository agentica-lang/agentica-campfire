## The steps of the passkeys: a software authenticator (`fixtures/authenticator.agc`) that answers the options of the
## app as a browser's `navigator.credentials` would, posting what it signs with the cookies of the browser of the
## steps. Its key is written to a folder of its own, removed when the scenario ends.

import BDD from "std/bdd"
import URI from "std/uri"
import Authenticator from "fixtures/authenticator"
import HttpSteps from "http_steps"

## The public address that the scenarios give the app: its host is the relying party, and the authenticator signs for
## this origin unless a step says another.
ORIGIN = "https://campfire.test"

## The steps of the authenticator.
def steps() -> List[BDD.Step]
  [
    BDD.step("my authenticator signs for {string}", &authenticator_for),
    BDD.step("I ask to add a passkey named {string} with the password {string}", &ask_to_add),
    BDD.step("my authenticator answers the passkey options", &answer_options),
    BDD.step("I send the same passkey answer again", &send_again),
    BDD.step("I sign in with my passkey", &sign_in),
    BDD.step("I ask to sign in with a passkey", &ask_to_sign_in),
    BDD.step("my authenticator answers the sign-in options", &answer_sign_in),
    BDD.step("I send the same sign-in answer again", &send_sign_in_again),
  ]
end

## The credential id of the authenticator of the scenario, as base64url.
def credential_id(ctx: BDD.Context) -> String = credential(ctx).cred_id_b64

private

KEY_CREDENTIAL = "passkey_credential"
KEY_OPTIONS = "passkey_options"
KEY_SENT = "passkey_sent"
OPTIONS_PATH = "/users/me/passkey_options"
PASSKEYS_PATH = "/users/me/passkeys"
KEY_HANDLE = "passkey_user_handle"
KEY_SIGN_IN_OPTIONS = "passkey_sign_in_options"
KEY_SIGN_IN_SENT = "passkey_sign_in_sent"
SIGN_IN_OPTIONS_PATH = "/session/passkey_options"
SIGN_IN_PATH = "/session/passkey"

def text_of(ctx: BDD.Context, key: String) -> String = BDD.get(ctx, key).unwrap!.string.unwrap!

def credential(ctx: BDD.Context) -> Authenticator.Credential
  JSON.decode(text_of(ctx, KEY_CREDENTIAL), Authenticator.Credential).unwrap!
end

def authenticator_for(ctx: BDD.Context, args: List[String]) -> BDD.Context
  dir = "#{System.env("TMPDIR").unwrap_or("/tmp")}/campfire-spec-passkey-#{OpenSSL.Random.hex(8)}"
  Dir.mkdir_private(dir).unwrap!
  made = BDD.set(ctx, KEY_CREDENTIAL, JSON.from(JSON.encode(Authenticator.create(dir, args[0]).unwrap!)))
  BDD.after(made) do |_| Path.remove(dir) end
end

# The start of adding a passkey; the options are kept when the app gives them.
def ask_to_add(ctx: BDD.Context, args: List[String]) -> BDD.Context
  form = URI.encode_www_form([
    URI.Pair(name: "name", value: args[0]),
    URI.Pair(name: "password_challenge", value: args[1]),
  ])

  asked = HttpSteps.post(ctx, OPTIONS_PATH, form)
  return asked if HttpSteps.last_status(asked) != 200

  BDD.set(asked, KEY_OPTIONS, JSON.from(HttpSteps.last_body(asked)))
end

# The authenticator keeps the user handle of the options, as a discoverable credential does.
def answer_options(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  options = text_of(ctx, KEY_OPTIONS)
  handle = JSON.parse(options).unwrap!.get("publicKey").unwrap!.get("user").unwrap!.get("id").unwrap!
  signed = Authenticator.register(credential(ctx), options).unwrap!
  kept = BDD.set(BDD.set(ctx, KEY_SENT, JSON.from(signed)), KEY_HANDLE, handle)
  HttpSteps.post_json(kept, PASSKEYS_PATH, signed)
end

def sign_in(ctx: BDD.Context, args: List[String]) -> BDD.Context = answer_sign_in(ask_to_sign_in(ctx, args), args)

def ask_to_sign_in(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  asked = HttpSteps.post(ctx, SIGN_IN_OPTIONS_PATH, "")
  return asked if HttpSteps.last_status(asked) != 200

  BDD.set(asked, KEY_SIGN_IN_OPTIONS, JSON.from(HttpSteps.last_body(asked)))
end

# A counter of 0, as many passkeys (synced ones) send: then only the app's challenge stops a replay.
def answer_sign_in(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  mine = credential(ctx)
  dir = mine.key_pem_path.slice(0, mine.key_pem_path.length - "/key.pem".length)
  signed = Authenticator.authenticate(mine, text_of(ctx, KEY_SIGN_IN_OPTIONS), dir, text_of(ctx, KEY_HANDLE)).unwrap!
  HttpSteps.post_json(BDD.set(ctx, KEY_SIGN_IN_SENT, JSON.from(signed)), SIGN_IN_PATH, signed)
end

def send_sign_in_again(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  HttpSteps.post_json(ctx, SIGN_IN_PATH, text_of(ctx, KEY_SIGN_IN_SENT))
end

def send_again(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  HttpSteps.post_json(ctx, PASSKEYS_PATH, text_of(ctx, KEY_SENT))
end
