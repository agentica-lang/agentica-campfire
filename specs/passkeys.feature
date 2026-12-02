Feature: Adding and deleting passkeys on the profile
  A person adds passkeys (WebAuthn) from their profile, names them, sees them listed and deletes them. Adding one needs
  the current password. The relying party is the host of `CAMPFIRE_BASE_URL` and the origin is that address; without
  one, passkeys are off. The script calls the start (`/users/me/passkey_options`, a form) and the finish
  (`/users/me/passkeys`, the credential as JSON); here a software authenticator answers in its place. A challenge works
  once, for 5 minutes, and only for the session that started it. The first admin is Ana, user 1; Bea is user 2 and Cy
  is user 3.

  Background:
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts
    And the first admin exists
    And a member "Bea" with the email "bea@example.com" exists
    And a member "Cy" with the email "cy@example.com" exists
    And I sign in as "bea@example.com"
    And my authenticator signs for "https://campfire.test"

  Scenario: A passkey is added, listed and stored as the authenticator made it
    When I get "/users/me/profile"
    Then the body contains "<h2>Passkeys</h2>"
    And the body contains "<form id=\"passkey-new\" method=\"post\" action=\"/users/me/passkey_options\""
    When I ask to add a passkey named "Laptop" with the password "another long password"
    Then the status is 200
    And the header "cache-control" is "no-store"
    And the options ask for a resident key and user verification
    When my authenticator answers the passkey options
    Then the status is 201
    And the body is "{\"location\":\"/users/me/profile\"}"
    And the passkey of user 2 is the credential of my authenticator
    And the query "select count(*) from passkey_challenges" gives 0
    When I get "/users/me/profile"
    Then the body contains "<li><span class=\"name\">Laptop</span> <span class=\"meta\">added"
    When I ask to add a passkey named "Phone" with the password "another long password"
    Then the options exclude the credential of my authenticator

  Scenario Outline: A start that does not work is refused before any challenge
    When I ask to add a passkey named "<name>" with the password "<password>"
    Then the status is 422
    And the query "select count(*) from passkey_challenges" gives 0

    Examples:
      | name                                                | password              |
      | Laptop                                              | wrong password        |
      |                                                     | another long password |
      | A name that is much longer than fifty characters... | another long password |

  Scenario: A start on another person's path, too many wrong passwords and an oversized answer are refused
    When I post to "/users/1/passkey_options" the form:
      | name               | Laptop                |
      | password_challenge | another long password |
    Then the status is 404
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And I send a passkey answer of 20000 bytes
    Then the status is 422
    And the query "select count(*) from passkey_challenges" gives 0
    When I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "wrong password"
    And I ask to add a passkey named "Laptop" with the password "another long password"
    Then the status is 429
    And the header "retry-after" is a whole number from 1 to 180

  Scenario: A credential that someone already has is refused
    Given user 3 has a passkey with the credential of my authenticator
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And my authenticator answers the passkey options
    Then the status is 422
    And the query "select count(*) from passkeys" gives 1

  Scenario Outline: A credential for another origin or relying party is refused
    Given my authenticator signs for "<origin>"
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And my authenticator answers the passkey options for the relying party "<rp>"
    Then the status is 422
    And the query "select count(*) from passkeys" gives 0

    Examples:
      | origin                     | rp            |
      | https://evil.test          | campfire.test |
      | https://campfire.test:8443 | campfire.test |
      | https://campfire.test      | evil.test     |

  Scenario: A challenge works once
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And my authenticator answers the passkey options
    Then the status is 201
    When I send the same passkey answer again
    Then the status is 422
    When another authenticator answers the same passkey options
    Then the status is 422
    And the query "select count(*) from passkeys" gives 1

  Scenario: A challenge works only for the session that started it, and only for 5 minutes
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And I sign in as "bea@example.com"
    And my authenticator answers the passkey options
    Then the status is 422
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And I run the sql "update passkey_challenges set expires_at = '2020-01-01 00:00:00.000000'"
    And my authenticator answers the passkey options
    Then the status is 422
    And the query "select count(*) from passkeys" gives 0

  Scenario: A person deletes their own passkey, and nobody else's
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And my authenticator answers the passkey options
    And I sign in as "cy@example.com"
    And I post to "/users/me/passkeys/1" the form:
      | _method | delete |
    Then the status is 404
    When I send a DELETE to "/users/2/passkeys/1"
    Then the status is 404
    When I sign in as "bea@example.com"
    And I post to "/users/me/passkeys/1" the form:
      | _method | delete |
    Then the status is 302
    And the header "location" is "/users/me/profile"
    And the query "select count(*) from passkeys" gives 0

  Scenario Outline: Deactivating or banning a person deletes their passkeys
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And my authenticator answers the passkey options
    And I sign in as "ana@example.com"
    And I post to "/users/2/<action>" the form:
      | x | y |
    Then the query "select count(*) from passkeys where user_id = 2" gives 0

    Examples:
      | action     |
      | deactivate |
      | ban        |
