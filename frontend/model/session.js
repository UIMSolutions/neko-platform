sap.ui.define([
  "sap/ui/model/json/JSONModel"
], function (JSONModel) {
  "use strict";

  /*
   * Sign-in state of the cockpit.
   *
   * The backend authenticates with a session cookie (POST /login, form fields
   * user/password/next → 303 on success, 401 wrong credentials, 429 locked).
   * The cookie is httpOnly, so the UI only remembers *that* and *as whom* it
   * signed in (sessionStorage, per tab). The backend stays the authority: an
   * expired session makes OData/REST calls fail and the UI returns to the login.
   *
   * Without a backend (npm run start:mock) /login does not exist (404): the UI
   * then signs in locally in demo mode, the mock server needs no credentials.
   */
  var STORAGE_KEY = "neko.platform.session";

  var oModel = new JSONModel(empty());

  function empty() {
    return { signedIn: false, user: "", initials: "", demo: false };
  }

  function read() {
    try {
      return JSON.parse(window.sessionStorage.getItem(STORAGE_KEY));
    } catch (e) {
      return null;
    }
  }

  function write(oData) {
    try {
      if (oData) {
        window.sessionStorage.setItem(STORAGE_KEY, JSON.stringify(oData));
      } else {
        window.sessionStorage.removeItem(STORAGE_KEY);
      }
    } catch (e) {
      // storage blocked (private mode): the session lasts until reload
    }
  }

  function initialsOf(sUser) {
    var aParts = String(sUser || "").split(/[\s._@-]+/).filter(Boolean);
    var s = aParts.length > 1 ? aParts[0][0] + aParts[1][0] : String(sUser || "?").substring(0, 2);
    return s.toUpperCase();
  }

  function form(mFields) {
    return Object.keys(mFields).map(function (sKey) {
      return encodeURIComponent(sKey) + "=" + encodeURIComponent(mFields[sKey]);
    }).join("&");
  }

  /** Error with a stable code, mapped to i18n texts by the login view. */
  function LoginError(sCode) {
    this.code = sCode;
    this.message = sCode;
  }

  var session = {
    LoginError: LoginError,

    getModel: function () {
      return oModel;
    },

    /** Re-read the remembered sign-in (after a reload). */
    restore: function () {
      var oData = read();
      oModel.setData(oData && oData.signedIn ? oData : empty());
    },

    isSignedIn: function () {
      return oModel.getProperty("/signedIn") === true;
    },

    _accept: function (sUser, bDemo) {
      var oData = { signedIn: true, user: sUser, initials: initialsOf(sUser), demo: bDemo };
      oModel.setData(oData);
      write(oData);
      return oData;
    },

    /**
     * Sign in at the backend. Resolves with the session data, rejects with a
     * LoginError (code: "credentials" | "locked" | "rejected" | "unavailable").
     */
    login: function (sUser, sPassword) {
      sUser = String(sUser || "").trim();
      if (!sUser || !sPassword) {
        return Promise.reject(new LoginError("missing"));
      }
      return fetch("login", {
        method: "POST",
        credentials: "same-origin",
        redirect: "manual", // success = 303 → opaque redirect, nothing is followed
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: form({ user: sUser, password: sPassword, next: "/start" })
      }).then(function (oResponse) {
        if (oResponse.type === "opaqueredirect" || (oResponse.ok && !/\/login(\?|$)/.test(oResponse.url))) {
          return this._accept(sUser, false);
        }
        switch (oResponse.status) {
          case 401: throw new LoginError("credentials");
          case 429: throw new LoginError("locked");
          case 403: throw new LoginError("rejected");
          case 404:
          case 405: return this._accept(sUser, true); // no backend login: mock server / demo
          default: throw new LoginError("unavailable");
        }
      }.bind(this), function () {
        throw new LoginError("unavailable");
      });
    },

    /**
     * Sign out at the backend (best effort) and forget the local state.
     * The backend's POST /logout requires the CSRF token of the session, which it
     * only renders into its pages, so it is read from the own account page first.
     */
    logout: function () {
      var bDemo = oModel.getProperty("/demo");
      oModel.setData(empty());
      write(null);
      if (bDemo) {
        return Promise.resolve();
      }
      return fetch("account", { credentials: "same-origin", redirect: "manual" }).then(function (oResponse) {
        return oResponse.type === "opaqueredirect" ? "" : oResponse.text();
      }).then(function (sHtml) {
        var aMatch = /name="_csrf"[^>]*value="([^"]+)"/.exec(sHtml || "");
        if (!aMatch) {
          return undefined; // no session any more
        }
        return fetch("logout", {
          method: "POST",
          credentials: "same-origin",
          redirect: "manual",
          headers: { "Content-Type": "application/x-www-form-urlencoded", "X-CSRF-Token": aMatch[1] },
          body: form({ _csrf: aMatch[1] })
        });
      }).catch(function () { /* offline: the local state is gone anyway */ });
    },

    /** The backend refused a call (401): the session has ended. */
    expire: function () {
      oModel.setData(empty());
      write(null);
    },

    _initialsOf: initialsOf
  };

  return session;
});
