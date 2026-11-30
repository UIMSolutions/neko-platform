sap.ui.define([
  "sap/ui/core/mvc/Controller",
  "sap/ui/core/routing/History",
  "sap/ui/core/UIComponent",
  "sap/ui/core/EventBus",
  "sap/m/MessageBox",
  "sap/m/MessageToast",
  "neko/platform/model/formatter",
  "neko/platform/model/session"
], function (Controller, History, UIComponent, EventBus, MessageBox, MessageToast, formatter, session) {
  "use strict";

  var CHANNEL = "neko.platform";

  return Controller.extend("neko.platform.controller.BaseController", {
    formatter: formatter,

    getRouter: function () {
      return UIComponent.getRouterFor(this);
    },

    /** View model; in onInit the view is not yet attached to the component, so fall back to it. */
    getModel: function (sName) {
      return this.getView().getModel(sName) || this.getOwnerComponent().getModel(sName);
    },

    getText: function (sKey, aArgs) {
      return this.getOwnerComponent().getModel("i18n").getResourceBundle().getText(sKey, aArgs);
    },

    /** FlexibleColumnLayoutSemanticHelper of the shell. */
    getHelper: function () {
      return this.getOwnerComponent().getHelper();
    },

    onNavBack: function () {
      if (History.getInstance().getPreviousHash() !== undefined) {
        window.history.go(-1);
      } else {
        this.getRouter().navTo("launchpad", {}, true);
      }
    },

    // ── Data refresh across pages ───────────────────────────────────────────

    /** Ask every page (and the shell's Overview) to reload its data. */
    publishRefresh: function () {
      EventBus.getInstance().publish(CHANNEL, "refresh");
    },

    subscribeRefresh: function (fnHandler) {
      EventBus.getInstance().subscribe(CHANNEL, "refresh", fnHandler, this);
    },

    unsubscribeRefresh: function (fnHandler) {
      EventBus.getInstance().unsubscribe(CHANNEL, "refresh", fnHandler, this);
    },

    /** Read and clear the dialog a launchpad tile requested ("register", "export", "import"). */
    takePendingAction: function () {
      var oUi = this.getModel("ui");
      var sAction = oUi.getProperty("/pendingAction");
      oUi.setProperty("/pendingAction", "");
      return sAction;
    },

    // ── Column actions (detail pages) ───────────────────────────────────────
    // A detail controller calls rememberRoute() in its route handler and sets
    // _closeRoute/_closeArgs(): where "close" leads to.

    rememberRoute: function (oEvent) {
      this._sRoute = oEvent.getParameter("name");
      this._mArgs = Object.assign({}, oEvent.getParameter("arguments"));
    },

    _navToLayout: function (sLayout) {
      if (sLayout) {
        this.getRouter().navTo(this._sRoute, Object.assign({}, this._mArgs, { layout: sLayout }), true);
      }
    },

    onFullScreen: function (oEvent) {
      this._navToLayout(this.getModel("ui").getProperty("/actionButtons/" + this._column(oEvent) + "/fullScreen"));
    },

    onExitFullScreen: function (oEvent) {
      this._navToLayout(this.getModel("ui").getProperty("/actionButtons/" + this._column(oEvent) + "/exitFullScreen"));
    },

    onCloseColumn: function () {
      this.getRouter().navTo(this._closeRoute, this._closeArgs ? this._closeArgs() : {});
    },

    /** "midColumn" or "endColumn", from the button's custom data. */
    _column: function (oEvent) {
      return oEvent.getSource().data("column") || "midColumn";
    },

    // ── OData helpers ───────────────────────────────────────────────────────

    /**
     * Invoke an unbound OData action (ActionImport) and resolve with the
     * returned entity as plain object.
     */
    callAction: function (sName, mParameters) {
      var oOperation = this.getModel().bindContext("/" + sName + "(...)");
      Object.keys(mParameters).forEach(function (sKey) {
        oOperation.setParameter(sKey, mParameters[sKey]);
      });
      return oOperation.execute().then(function () {
        return oOperation.getBoundContext().getObject();
      });
    },

    /** Wrap a promise with the busy indicator and uniform error handling. */
    withBusy: function (oPromise, sSuccessKey) {
      var oUi = this.getModel("ui");
      oUi.setProperty("/busy", true);
      return oPromise.then(function (vResult) {
        if (sSuccessKey) {
          MessageToast.show(this.getText(sSuccessKey));
        }
        return vResult;
      }.bind(this)).catch(function (oError) {
        this.showError(oError);
        throw oError;
      }.bind(this)).finally(function () {
        oUi.setProperty("/busy", false);
      });
    },

    showError: function (oError) {
      if (oError && oError.status === 401) {
        // The backend session ended: sign in again.
        session.expire();
        MessageToast.show(this.getText("login.expired"));
        this.getRouter().navTo("login", {}, true);
        return;
      }
      var sMessage = (oError && oError.error && oError.error.message) || (oError && oError.message) || String(oError);
      MessageBox.error(sMessage, { title: this.getText("error.title") });
    },

    // ── Dialogs (fragments in fragment/, controller = this) ─────────────────

    openDialog: function (sName) {
      this._dialogs = this._dialogs || {};
      if (!this._dialogs[sName]) {
        this._dialogs[sName] = this.loadFragment({ name: "neko.platform.fragment." + sName });
      }
      return this._dialogs[sName].then(function (oDialog) {
        oDialog.open();
        return oDialog;
      });
    },

    closeDialog: function (sName) {
      if (this._dialogs && this._dialogs[sName]) {
        this._dialogs[sName].then(function (oDialog) { oDialog.close(); });
      }
    },

    onCloseDialog: function (oEvent) {
      var oControl = oEvent.getSource();
      while (oControl && !oControl.isA("sap.m.Dialog")) {
        oControl = oControl.getParent();
      }
      if (oControl) {
        oControl.close();
      }
    },

    /** URL of a transfer document (REST); relative, so it also works behind the approuter. */
    packageUrl: function (sTransferId) {
      return "rest/v1/transfers/" + encodeURIComponent(sTransferId) + "/package";
    }
  });
});
