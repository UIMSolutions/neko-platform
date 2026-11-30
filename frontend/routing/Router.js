sap.ui.define([
  "sap/f/routing/Router",
  "neko/platform/model/session"
], function (Router, session) {
  "use strict";

  var LOGIN = "login";

  /**
   * sap.f router (navigates sap.m.App and the FlexibleColumnLayout) with a sign-in guard: every hash except "login" requires a
   * session. The requested hash is kept and restored after the sign-in, so deep
   * links (e.g. #/services/billing) survive the login.
   */
  return Router.extend("neko.platform.routing.Router", {
    parse: function (sHash) {
      if (sHash !== LOGIN && !session.isSignedIn()) {
        this._sPendingHash = sHash;
        this.getHashChanger().replaceHash(LOGIN);
        return;
      }
      if (sHash === LOGIN && session.isSignedIn()) {
        this.getHashChanger().replaceHash("");
        return;
      }
      Router.prototype.parse.apply(this, arguments);
    },

    /** Continue to the page that was requested before the sign-in. */
    navToPending: function () {
      var sHash = this._sPendingHash || "";
      this._sPendingHash = "";
      this.getHashChanger().replaceHash(sHash);
    }
  });
});
