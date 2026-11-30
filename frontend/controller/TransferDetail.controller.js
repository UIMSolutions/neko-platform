sap.ui.define([
  "neko/platform/controller/BaseController",
  "sap/m/library"
], function (BaseController, mobileLibrary) {
  "use strict";

  var URLHelper = mobileLibrary.URLHelper;

  return BaseController.extend("neko.platform.controller.TransferDetail", {
    _closeRoute: "transfers",

    onInit: function () {
      var oRouter = this.getRouter();
      oRouter.getRoute("transfer").attachPatternMatched(this._onRouteMatched, this);
      oRouter.getRoute("transferDocument").attachPatternMatched(this._onRouteMatched, this);
      this.subscribeRefresh(this._refresh);
    },

    onExit: function () {
      this.unsubscribeRefresh(this._refresh);
    },

    _onRouteMatched: function (oEvent) {
      this.rememberRoute(oEvent);
      this._sId = decodeURIComponent(oEvent.getParameter("arguments").id);
      this.getView().bindElement({ path: "/Transfers('" + this._sId.replace(/'/g, "''") + "')" });
    },

    _refresh: function () {
      var oBinding = this.getView().getElementBinding();
      if (oBinding) {
        oBinding.refresh();
      }
    },

    /** Open the sealed transfer document in the third column. */
    onShowDocument: function () {
      this.getRouter().navTo("transferDocument", {
        id: encodeURIComponent(this._sId),
        layout: this.getHelper().getNextUIState(2).layout
      });
    },

    onDownload: function () {
      URLHelper.redirect(this.packageUrl(this._sId), true);
    }
  });
});
