sap.ui.define([
  "neko/platform/controller/BaseController",
  "sap/m/MessageToast",
  "sap/m/library"
], function (BaseController, MessageToast, mobileLibrary) {
  "use strict";

  var URLHelper = mobileLibrary.URLHelper;

  return BaseController.extend("neko.platform.controller.TransferDocument", {
    _closeRoute: "transfer",

    onInit: function () {
      this.getRouter().getRoute("transferDocument").attachPatternMatched(this._onRouteMatched, this);
    },

    /** Closing the third column returns to list + detail. */
    _closeArgs: function () {
      return {
        id: encodeURIComponent(this._sId),
        layout: this.getModel("ui").getProperty("/actionButtons/endColumn/closeColumn") || undefined
      };
    },

    _onRouteMatched: function (oEvent) {
      this.rememberRoute(oEvent);
      this._sId = decodeURIComponent(oEvent.getParameter("arguments").id);
      this.getView().bindElement({ path: "/Transfers('" + this._sId.replace(/'/g, "''") + "')" });
      this._load();
    },

    _load: function () {
      var oUi = this.getModel("ui");
      var sId = this._sId;
      oUi.setProperty("/transferDocument", { loading: true, text: "", error: "" });
      fetch(this.packageUrl(sId), { credentials: "same-origin", headers: { Accept: "application/json" } })
        .then(function (oResponse) {
          if (oResponse.status === 401) {
            var oError = new Error("unauthorized");
            oError.status = 401;
            throw oError;
          }
          if (!oResponse.ok) {
            throw new Error(this.getText("transfer.documentUnavailable", [oResponse.status]));
          }
          return oResponse.text();
        }.bind(this))
        .then(function (sText) {
          if (sId !== this._sId) {
            return; // another transfer was opened meanwhile
          }
          var sPretty = sText;
          try {
            sPretty = JSON.stringify(JSON.parse(sText), null, 2);
          } catch (e) {
            // not JSON: show as is
          }
          oUi.setProperty("/transferDocument", { loading: false, text: sPretty, error: "" });
        }.bind(this))
        .catch(function (oError) {
          if (oError && oError.status === 401) {
            this.showError(oError);
            return;
          }
          oUi.setProperty("/transferDocument", { loading: false, text: "",
            error: (oError && oError.message) || this.getText("transfer.documentUnavailable", ["–"]) });
        }.bind(this));
    },

    onCopy: function () {
      var sText = this.getModel("ui").getProperty("/transferDocument/text");
      if (navigator.clipboard) {
        navigator.clipboard.writeText(sText).then(function () {
          MessageToast.show(this.getText("transfer.copied"));
        }.bind(this));
      }
    },

    onDownload: function () {
      URLHelper.redirect(this.packageUrl(this._sId), true);
    }
  });
});
