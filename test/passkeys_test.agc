import Passkeys from "../src/campfire/passkeys"

private

def main() -> Void
  Test.run([
    Test.test("the relying party is the domain of the base url, and there is none without a domain") do
      rp = Passkeys.relying_party("https://Campfire.Example:8443", "Campfire").unwrap!
      try Test.eq(rp.id, "campfire.example")
      try Test.eq(rp.origin, "https://Campfire.Example:8443")
      try Test.eq(Passkeys.relying_party("http://localhost:3000", "Campfire").unwrap!.id, "localhost")

      hosts = [
        "", "https://1.2.3.4", "https://[::1]:8443", "https://2130706433", "https://0x7f.0.0.1", "https://a.b.",
        "https://bücher.example",
      ]

      Test.eq(hosts.select do |url| Passkeys.relying_party(url, "Campfire").some? end, [])
    end,
  ])
end
