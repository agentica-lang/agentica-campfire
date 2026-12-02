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
    BDD.step("my authenticator answers the passkey options for the relying party {string}", &answer_for_rp),
    BDD.step("I send the same passkey answer again", &send_again),
    BDD.step("I send a passkey answer of {int} bytes", &send_big),
    BDD.step("another authenticator answers the same passkey options", &other_answers),
    BDD.step("the options ask for a resident key and user verification", &options_ask_resident),
    BDD.step("the options exclude the credential of my authenticator", &options_exclude_mine),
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

def answer_options(ctx: BDD.Context, _args: List[String]) -> BDD.Context = answer(ctx, none)

def answer_for_rp(ctx: BDD.Context, args: List[String]) -> BDD.Context = answer(ctx, some(args[0]))

def answer(ctx: BDD.Context, rp_id: Optional[String]) -> BDD.Context
  signed = Authenticator.register(credential(ctx), text_of(ctx, KEY_OPTIONS), rp_id).unwrap!
  HttpSteps.post_json(BDD.set(ctx, KEY_SENT, JSON.from(signed)), PASSKEYS_PATH, signed)
end

# A new key answers the options that were answered already: only the challenge can refuse it, since its credential id
# is new.
def other_answers(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  dir = "#{System.env("TMPDIR").unwrap_or("/tmp")}/campfire-spec-passkey-#{OpenSSL.Random.hex(8)}"
  Dir.mkdir_private(dir).unwrap!
  other = Authenticator.create(dir, credential(ctx).origin).unwrap!
  signed = Authenticator.register(other, text_of(ctx, KEY_OPTIONS)).unwrap!
  BDD.after(HttpSteps.post_json(ctx, PASSKEYS_PATH, signed)) do |_| Path.remove(dir) end
end

def send_again(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  HttpSteps.post_json(ctx, PASSKEYS_PATH, text_of(ctx, KEY_SENT))
end

def send_big(ctx: BDD.Context, args: List[String]) -> BDD.Context
  HttpSteps.post_json(ctx, PASSKEYS_PATH, "x" * args[0].to_i!)
end

def options_ask_resident(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  key = JSON.parse(text_of(ctx, KEY_OPTIONS)).unwrap!.get("publicKey").unwrap!
  selection = key.get("authenticatorSelection").unwrap!
  resident = selection.get("residentKey").unwrap!.string.unwrap! == "required"
  verified = selection.get("userVerification").unwrap!.string.unwrap! == "required"
  BDD.assert(ctx, resident and verified, "the options were #{selection}")
end

def options_exclude_mine(ctx: BDD.Context, _args: List[String]) -> BDD.Context
  key = JSON.parse(text_of(ctx, KEY_OPTIONS)).unwrap!.get("publicKey").unwrap!
  excluded = key.get("excludeCredentials").unwrap!.list.unwrap!.map do |one| one.get("id").unwrap!.string.unwrap! end
  BDD.assert(ctx, excluded == [credential_id(ctx)], "the options excluded #{excluded}")
end
