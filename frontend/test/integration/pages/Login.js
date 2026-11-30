sap.ui.define([
  "sap/ui/test/Opa5",
  "sap/ui/test/actions/EnterText",
  "sap/ui/test/actions/Press"
], function (Opa5, EnterText, Press) {
  "use strict";

  var sViewName = "Login";

  Opa5.createPageObjects({
    onTheLoginPage: {
      actions: {
        iSignInAs: function (sUser, sPassword) {
          this.waitFor({
            id: "loginUser",
            viewName: sViewName,
            actions: new EnterText({ text: sUser }),
            errorMessage: "No user field on the login page"
          });
          this.waitFor({
            id: "loginPassword",
            viewName: sViewName,
            actions: new EnterText({ text: sPassword }),
            errorMessage: "No password field on the login page"
          });
          return this.waitFor({
            id: "loginButton",
            viewName: sViewName,
            actions: new Press(),
            errorMessage: "No sign-in button on the login page"
          });
        }
      },
      assertions: {
        iSeeTheLoginPage: function () {
          return this.waitFor({
            id: "loginCard",
            viewName: sViewName,
            success: function () {
              Opa5.assert.ok(true, "The login page is shown");
            },
            errorMessage: "The login page is not shown"
          });
        }
      }
    }
  });
});
