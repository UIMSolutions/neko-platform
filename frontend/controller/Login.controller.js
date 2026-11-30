sap.ui.define([
  "neko/platform/controller/BaseController",
  "neko/platform/model/session",
  "sap/ui/model/json/JSONModel",
  "sap/m/MessageToast"
], function (BaseController, session, JSONModel, MessageToast) {
  "use strict";

  return BaseController.extend("neko.platform.controller.Login", {
    onInit: function () {
      this.getView().setModel(new JSONModel({ user: "", password: "", error: "", busy: false }), "login");
      this.getRouter().getRoute("login").attachPatternMatched(this._onRouteMatched, this);
    },

    _onRouteMatched: function () {
      var oLogin = this.getModel("login");
      oLogin.setProperty("/password", "");
      oLogin.setProperty("/busy", false);
      setTimeout(function () {
        this.byId(oLogin.getProperty("/user") ? "loginPassword" : "loginUser").focus();
      }.bind(this), 0);
    },

    onSubmit: function () {
      var oLogin = this.getModel("login");
      if (oLogin.getProperty("/busy")) {
        return;
      }
      oLogin.setProperty("/error", "");
      oLogin.setProperty("/busy", true);

      session.login(oLogin.getProperty("/user"), oLogin.getProperty("/password")).then(function (oSession) {
        oLogin.setProperty("/password", "");
        if (oSession.demo) {
          MessageToast.show(this.getText("login.demo"));
        }
        this.getRouter().navToPending();
      }.bind(this)).catch(function (oError) {
        var sCode = (oError && oError.code) || "unavailable";
        oLogin.setProperty("/error", this.getText("login.error." + sCode));
        oLogin.setProperty("/password", "");
        this.byId("loginPassword").focus();
      }.bind(this)).finally(function () {
        oLogin.setProperty("/busy", false);
      });
    }
  });
});
