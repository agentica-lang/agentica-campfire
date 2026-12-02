/* Passkeys (WebAuthn) with navigator.credentials. The server sends the options as JSON with the binary fields in
   base64url, and takes the credential back the same way; this file turns them into ArrayBuffers and back. The form
   that adds a passkey (the profile, #passkey-new) and the button that signs in with one (the sign-in page,
   #passkey-sign-in) are hidden in the page and shown only where the browser has WebAuthn: they cannot work without
   this file. Where the browser can, the sign-in page also offers the passkeys in the email field (conditional UI);
   the button cancels that request and asks again. */
export function startPasskeys() {
  "use strict";

  if (!window.PublicKeyCredential || !navigator.credentials || !window.fetch || !window.URLSearchParams) {
    return;
  }

  startAdding(document.getElementById("passkey-new"));
  startSigningIn(document.getElementById("passkey-sign-in"));
}

function startSigningIn(box) {
  if (!box) {
    return;
  }

  var status = box.querySelector("[aria-live]");
  var pending = null;
  var waiting = false;
  var conditionalUI = false;
  box.hidden = false;

  // A conditional request waits in the email field until the person picks a passkey; it is asked again before its
  // challenge expires (5 minutes) and after a failure, so the field keeps offering the passkeys.
  function signIn(conditional) {
    if (pending) {
      pending.abort();
    }
    var controller = new AbortController();
    pending = controller;
    waiting = conditional;
    return post(box.dataset.options, "", "application/x-www-form-urlencoded", controller.signal)
      .then(function (options) {
        var request = { publicKey: requestOptions(options), signal: controller.signal };
        if (conditional) {
          request.mediation = "conditional";
        }
        return navigator.credentials.get(request);
      })
      .then(function (credential) {
        waiting = false;
        return post(box.dataset.finish, JSON.stringify(credentialJSON(credential)), "application/json");
      })
      .then(function (answer) {
        window.location.assign(answer.location);
      })
      .catch(function (error) {
        if (pending !== controller || error.name === "AbortError") {
          return;
        }
        if (!conditional) {
          say(status, error.message || "The passkey did not sign you in.");
        }
        if (conditionalUI) {
          window.setTimeout(function () {
            if (pending === controller) {
              signIn(true);
            }
          }, 10000);
        }
      });
  }

  box.querySelector("button").addEventListener("click", function () {
    say(status, "");
    signIn(false);
  });

  if (PublicKeyCredential.isConditionalMediationAvailable) {
    PublicKeyCredential.isConditionalMediationAvailable().then(function (available) {
      if (available) {
        conditionalUI = true;
        if (!pending) {
          signIn(true);
        }
        window.setInterval(function () {
          if (waiting) {
            signIn(true);
          }
        }, 240000);
      }
    });
  }
}

function startAdding(form) {
  if (!form) {
    return;
  }

  var status = form.querySelector("[aria-live]");
  var busy = false;
  form.hidden = false;

  form.addEventListener("submit", function (event) {
    event.preventDefault();
    if (busy) {
      return;
    }
    busy = true;
    say(status, "");
    var body = new URLSearchParams(new FormData(form));
    post(form.action, body, "application/x-www-form-urlencoded")
      .then(function (options) {
        return navigator.credentials.create(creationOptions(options));
      })
      .then(function (credential) {
        return post(form.dataset.finish, JSON.stringify(credentialJSON(credential)), "application/json");
      })
      .then(function (answer) {
        window.location.assign(answer.location);
      })
      .catch(function (error) {
        busy = false;
        say(status, error.message || "The passkey was not added.");
      });
  });
}

// Posts `body` and gives the JSON of a 2xx answer; any other answer is an error with the message of its JSON.
function post(url, body, type, signal) {
  return fetch(url, {
    method: "POST",
    body: body,
    headers: { "Content-Type": type, Accept: "application/json" },
    credentials: "same-origin",
    signal: signal,
  }).then(function (response) {
    return response.json().then(
      function (json) {
        if (!response.ok) {
          throw new Error(json.error || "The request failed.");
        }
        return json;
      },
      function () {
        throw new Error("The request failed.");
      },
    );
  });
}

function say(node, text) {
  if (node) {
    node.textContent = text;
  }
}

function creationOptions(json) {
  var key = json.publicKey;
  key.challenge = bytes(key.challenge);
  key.user.id = bytes(key.user.id);
  (key.excludeCredentials || []).forEach(function (one) {
    one.id = bytes(one.id);
  });
  return { publicKey: key };
}

function requestOptions(json) {
  var key = json.publicKey;
  key.challenge = bytes(key.challenge);
  (key.allowCredentials || []).forEach(function (one) {
    one.id = bytes(one.id);
  });
  return key;
}

function credentialJSON(credential) {
  var response = credential.response;
  var json = {
    id: credential.id,
    rawId: text(credential.rawId),
    type: credential.type,
    response: { clientDataJSON: text(response.clientDataJSON) },
    extensions: credential.getClientExtensionResults ? credential.getClientExtensionResults() : {},
  };
  if (response.attestationObject) {
    json.response.attestationObject = text(response.attestationObject);
  }
  if (response.authenticatorData) {
    json.response.authenticatorData = text(response.authenticatorData);
    json.response.signature = text(response.signature);
    json.response.userHandle = response.userHandle ? text(response.userHandle) : null;
  }
  return json;
}

// base64url to bytes, and back.
function bytes(base64url) {
  var base64 = base64url.replace(/-/g, "+").replace(/_/g, "/");
  var binary = atob(base64 + "===".slice((base64.length + 3) % 4));
  var out = new Uint8Array(binary.length);
  for (var i = 0; i < binary.length; i++) {
    out[i] = binary.charCodeAt(i);
  }
  return out.buffer;
}

function text(buffer) {
  var view = new Uint8Array(buffer);
  var binary = "";
  for (var i = 0; i < view.length; i++) {
    binary += String.fromCharCode(view[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
