sap.ui.define([
  "neko/platform/controller/BaseController",
  "sap/m/MessageBox",
  "sap/m/library"
], function (BaseController, MessageBox, mobileLibrary) {
  "use strict";

  var URLHelper = mobileLibrary.URLHelper;

  return BaseController.extend("neko.platform.controller.Launchpad", {
    onNavigate: function (oEvent) {
      this.getRouter().navTo(oEvent.getSource().data("route"));
    },

    /** Action tiles open a dialog on the target page (picked up by its route handler). */
    onAction: function (oEvent) {
      var oTile = oEvent.getSource();
      this.getModel("ui").setProperty("/pendingAction", oTile.data("action"));
      this.getRouter().navTo(oTile.data("route"));
    },

    onExternal: function (oEvent) {
      URLHelper.redirect(oEvent.getSource().data("href"), true);
    },

    onShowDomain: function () {
      var oContext = this.getView().getBindingContext();
      var sDomain = this.formatter.domainText.call(this, oContext && oContext.getProperty("Domain"));
      MessageBox.information(this.getText("launchpad.domainInfo", [sDomain]), {
        title: this.getText("shell.domain")
      });
    }
  });
});
