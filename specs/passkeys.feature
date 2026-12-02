Feature: Adding and deleting passkeys on the profile
  A person adds passkeys (WebAuthn) from their profile, names them, sees them listed and deletes them. Adding one needs
  the current password. The relying party is the host of `CAMPFIRE_BASE_URL` and the origin is that address; without
  one, passkeys are off. The ceremony itself (origin, relying party, user verification, resident key, counter, size of
  the answer) is the `webauthn` package's and is tested in its specs; these scenarios test what the app owns. The
  script calls the start (`/users/me/passkey_options`, a form) and the finish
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

  Scenario: A passkey is added with the current password, listed and stored as the authenticator made it
    When I ask to add a passkey named "Laptop" with the password "wrong password"
    Then the status is 422
    And the query "select count(*) from passkey_challenges" gives 0
    When I get "/users/me/profile"
    Then the body contains "<h2>Passkeys</h2>"
    When I ask to add a passkey named "Laptop" with the password "another long password"
    Then the status is 200
    And the header "cache-control" is "no-store"
    When my authenticator answers the passkey options
    Then the status is 201
    And the body is "{\"location\":\"/users/me/profile\"}"
    And the passkey of user 2 is the credential of my authenticator
    And the query "select count(*) from passkey_challenges" gives 0
    When I get "/users/me/profile"
    Then the body contains "<li><span class=\"name\">Laptop</span> <span class=\"meta\">added"

  Scenario: A challenge works once, only for the session that started it, and only for 5 minutes
    When I ask to add a passkey named "Laptop" with the password "another long password"
    And my authenticator answers the passkey options
    Then the status is 201
    When I send the same passkey answer again
    Then the status is 422
    When I ask to add a passkey named "Phone" with the password "another long password"
    And I sign in as "bea@example.com"
    And my authenticator answers the passkey options
    Then the status is 422
    When I ask to add a passkey named "Phone" with the password "another long password"
    And I run the sql "update passkey_challenges set expires_at = '2020-01-01 00:00:00.000000'"
    And my authenticator answers the passkey options
    Then the status is 422
    And the query "select count(*) from passkeys" gives 1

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
    And the query "select count(*) from passkey_challenges" gives 0

    Examples:
      | action     |
      | deactivate |
      | ban        |
