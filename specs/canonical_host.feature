Feature: Secure cookies and the address of the app
  With CAMPFIRE_SECURE_COOKIES=true the session cookie is `Secure`, which a browser drops over plain HTTP, so a person
  who reaches the app by a name that is not the public one (a LAN name that skips the HTTPS proxy) would sign in and
  land on the sign-in page again with no error. When CAMPFIRE_BASE_URL is set too, a request whose `Host` is not the
  host of that address is sent there: a read gets a 301, a form that is posted gets a page with a link to that address
  and nothing is processed. The health checks and the messages API of the bots, which use no cookie, are left alone.
  The first admin is Ana, user 1. The client of these specs sends `Host: 127.0.0.1:PORT`.

  Scenario Outline: Another Host is sent to the public address, with the path and the query
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts with secure cookies
    And the first admin exists but is not signed in
    When I get "<path>"
    Then the status is 301
    And the header "location" is "https://campfire.test<path>"
    And the header "set-cookie" is ""

    Examples:
      | path                |
      | /                   |
      | /session/new        |
      | /rooms/1?before=9   |
      | /assets/missing.css |

  Scenario: A path with escapes is sent on in the same form
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts with secure cookies
    When I send "GET" to "/caf%C3%A9/a%20b?q=a%20b&r=%E2%82%AC" the text "" with the Host "other.test"
    Then the status is 301
    And the header "location" is "https://campfire.test/caf%C3%A9/a%20b?q=a%20b&r=%E2%82%AC"

  Scenario: A HEAD is sent to the public address too
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts with secure cookies
    When I send a HEAD to "/rooms/1"
    Then the status is 301
    And the header "location" is "https://campfire.test/rooms/1"

  Scenario Outline: A public address with a port is matched the way a browser sends the Host
    Given a fresh database
    And the app is given the public address "<address>"
    And the app starts with secure cookies
    When I send "GET" to "/first_run" the text "" with the Host "<host>"
    Then the status is <status>

    Examples:
      | address                     | host               | status |
      | https://campfire.test       | campfire.test:443  | 200    |
      | https://campfire.test:8443  | campfire.test:8443 | 200    |
      | https://campfire.test:8443  | campfire.test      | 301    |

  Scenario: A form posted to another Host shows the address, with no form, and makes no session
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts with secure cookies
    And the first admin exists but is not signed in
    When I post to "/session" the form:
      | email_address | ana@example.com       |
      | password      | correct horse battery |
    Then the status is 421
    And the body contains "<a href=\"https://campfire.test\">"
    And the body does not contain "<form"
    And the header "set-cookie" is ""
    And the query "select count(*) from sessions" gives 0

  Scenario Outline: The Host of the public address signs in and gets the secure cookie
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts with secure cookies
    And the first admin exists but is not signed in
    When I send "GET" to "/session/new" the text "" with the Host "<host>"
    Then the status is 200
    When I send "POST" to "/session" the text "email_address=ana%40example.com&password=correct+horse+battery" with the Host "<host>"
    Then the status is 302
    And the header "location" is "/"
    And the header "set-cookie" contains "__Host-session_token="
    And the query "select count(*) from sessions" gives 1

    Examples:
      | host                |
      | campfire.test       |
      | Campfire.TEST       |
      | campfire.test:443   |

  Scenario Outline: The health checks and the messages API of the bots do not depend on the Host
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts with secure cookies
    When I get "<path>"
    Then the status is <status>

    Examples:
      | path                              | status |
      | /up                               | 200    |
      | /health                           | 200    |
      | /rooms/1/3-aaaaBBBB1111/messages  | 404    |

  Scenario: Without secure cookies the Host does not matter
    Given a fresh database
    And the app is given the public address "https://campfire.test"
    And the app starts
    When I get "/first_run"
    Then the status is 200

  Scenario: With secure cookies and no public address the Host does not matter
    Given a fresh database
    And the app starts with secure cookies
    When I get "/first_run"
    Then the status is 200
