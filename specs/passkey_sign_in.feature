Feature: Signing in with a passkey
  The sign-in page offers a passkey (WebAuthn) with no email: the script asks for options
  (`/session/passkey_options`), bound to a random value in the session cookie of the browser, and sends the assertion
  (`/session/passkey`), which starts the same session that a password does. The app finds the passkey by its credential
  ID and checks the assertion against the user handle stored with it. The checks of the ceremony itself are the
  `webauthn` package's and are tested in its specs. Bea is user 2, and adds a passkey with her password first.

  Background:
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts
    And the first admin exists
    And a member "Bea" with the email "bea@example.com" exists
    And I sign in as "bea@example.com"
    And my authenticator signs for "https://campfire.test"
    And I ask to add a passkey named "Laptop" with the password "another long password"
    And my authenticator answers the passkey options
    And the browser has no cookies

  Scenario: A passkey signs its owner in, with no email, and its use is stored
    When I get "/session/new"
    Then the body contains "<p id=\"passkey-sign-in\" data-options=\"/session/passkey_options\""
    And the body contains "autocomplete=\"username webauthn\""
    When I sign in with my passkey
    Then the status is 200
    And the header "cache-control" is "no-store"
    And the body is "{\"location\":\"/\"}"
    When I get "/users/me/sidebar"
    Then the body contains "Signed in as Bea"
    And the query "select count(*) from sessions where user_id = 2" gives 2
    And the query "select count(*) from passkeys where last_used_at is not null" gives 1
    And the passkey of user 2 is the credential of my authenticator
    When the browser has no cookies
    And I sign in with my passkey
    Then the status is 200

  Scenario: A sign-in challenge works once
    When I ask to sign in with a passkey
    And the browser saves a copy of its cookies
    And my authenticator answers the sign-in options
    Then the status is 200
    When the browser restores its saved cookies
    And I send the same sign-in answer again
    Then the status is 422
    And the query "select count(*) from sessions where user_id = 2" gives 2

  Scenario Outline: A deleted passkey or a person who cannot sign in gets no session
    When I run the sql "<sql>"
    And I sign in with my passkey
    Then the status is 422
    And the query "select count(*) from sessions where user_id = 2" gives 1

    Examples:
      | sql                                       |
      | delete from passkeys                      |
      | update users set status = 1 where id = 2  |
      | update users set role = 2 where id = 2    |
