sap.ui.define([
  "neko/platform/controller/BaseController",
  "neko/platform/model/session",
  "sap/f/library",
  "sap/m/Menu",
  "sap/m/MenuItem",
  "sap/m/library",
  "sap/ui/core/Theming",
  "sap/ui/Device"
], function (BaseController, session, fLibrary, Menu, MenuItem, mobileLibrary, Theming, Device) {
  "use strict";

  var LayoutType = fLibrary.LayoutType;
  var URLHelper = mobileLibrary.URLHelper;

  /* Side navigation key of each route. */
  var NAV_KEY = {
    launchpad: "home",
    services: "services",
    service: "services",
    transfers: "transfers",
    transfer: "transfers",
    transferDocument: "transfers"
  };

  /* Default column count of each route (1 = list, 2 = list + detail, 3 = + document). */
  var COLUMNS = { service: 1, transfer: 1, transferDocument: 2 };

  return BaseController.extend("neko.platform.controller.Shell", {
    onInit: function () {
      this.getOwnerComponent().setFlexibleColumnLayout(this.byId("fcl"));
      // Overview singleton = binding context of the shell and all its pages.
      // ExportTargets is only needed by the export dialog, so select it explicitly.
      this.getView().bindElement({ path: "/Overview", parameters: { $select: "ExportTargets" } });

      this.getRouter().attachRouteMatched(this._onRouteMatched, this);
      this.subscribeRefresh(this._refreshOverview);
      this.getModel("ui").setProperty("/dark", /dark/.test(Theming.getTheme()));
    },

    onExit: function () {
      this.unsubscribeRefresh(this._refreshOverview);
      if (this._oUserMenu) {
        this._oUserMenu.destroy();
      }
    },

    _onRouteMatched: function (oEvent) {
      var sRoute = oEvent.getParameter("name");
      if (sRoute === "login") {
        return;
      }
      var oUi = this.getModel("ui");
      var mArgs = oEvent.getParameter("arguments") || {};
      var oHelper = this.getHelper();
      var sLayout = mArgs.layout;
      if (!sLayout || !LayoutType[sLayout]) {
        sLayout = COLUMNS[sRoute] ? oHelper.getNextUIState(COLUMNS[sRoute]).layout : LayoutType.OneColumn;
      }
      oUi.setProperty("/layout", sLayout);
      oUi.setProperty("/navKey", NAV_KEY[sRoute] || "home");
      this._updateActionButtons();
      if (Device.system.phone) {
        oUi.setProperty("/sideExpanded", false);
      }
    },

    onStateChange: function (oEvent) {
      // The browser width changed: the helper may show fewer columns.
      if (oEvent.getParameter("isResize")) {
        this._updateActionButtons();
      }
    },

    _updateActionButtons: function () {
      var oState = this.getHelper().getCurrentUIState();
      this.getModel("ui").setProperty("/actionButtons", oState.actionButtonsInfo);
    },

    _refreshOverview: function () {
      var oBinding = this.getView().getElementBinding();
      if (oBinding) {
        oBinding.refresh();
      }
    },

    // ── Header ──────────────────────────────────────────────────────────────

    onMenuButtonPress: function () {
      var oUi = this.getModel("ui");
      oUi.setProperty("/sideExpanded", !oUi.getProperty("/sideExpanded"));
    },

    onHome: function () {
      this.getRouter().navTo("launchpad");
    },

    onRefresh: function () {
      this.publishRefresh();
    },

    onAvatarPress: function (oEvent) {
      if (!this._oUserMenu) {
        this._oUserMenu = new Menu({
          title: "{session>/user}",
          itemSelected: this._onUserMenuSelect.bind(this),
          items: [
            new MenuItem({ key: "account", text: "{i18n>nav.account}", icon: "sap-icon://person-placeholder",
              visible: "{= !${session>/demo} }" }),
            new MenuItem({ key: "theme", icon: "sap-icon://palette",
              text: "{= ${ui>/dark} ? ${i18n>shell.themeLight} : ${i18n>shell.themeDark} }" }),
            new MenuItem({ key: "logout", text: "{i18n>nav.logout}", icon: "sap-icon://log", startsSection: true })
          ]
        });
        this.getView().addDependent(this._oUserMenu);
      }
      this._oUserMenu.openBy(oEvent.getParameter("avatar") || this.byId("avatar"));
    },

    _onUserMenuSelect: function (oEvent) {
      this._handleKey(oEvent.getParameter("item").getKey());
    },

    // ── Side navigation ─────────────────────────────────────────────────────

    onSideNavigationSelect: function (oEvent) {
      this._handleKey(oEvent.getParameter("item").getKey());
    },

    _handleKey: function (sKey) {
      var oRouter = this.getRouter();
      switch (sKey) {
        case "home": oRouter.navTo("launchpad"); break;
        case "services": oRouter.navTo("services"); break;
        case "transfers": oRouter.navTo("transfers"); break;
        // pages of the backend's own web interface (same session cookie)
        case "monitoring": URLHelper.redirect("status", true); this._resetNavKey(); break;
        case "account": URLHelper.redirect("account", true); this._resetNavKey(); break;
        case "theme": this._toggleTheme(); break;
        case "logout": this._logout(); break;
        default: break;
      }
    },

    /** External entries open a new tab; keep the current page selected. */
    _resetNavKey: function () {
      var oUi = this.getModel("ui");
      var sKey = oUi.getProperty("/navKey");
      oUi.setProperty("/navKey", "");
      oUi.setProperty("/navKey", sKey);
    },

    _toggleTheme: function () {
      var oUi = this.getModel("ui");
      var bDark = !oUi.getProperty("/dark");
      oUi.setProperty("/dark", bDark);
      Theming.setTheme(bDark ? "sap_fiori_3_dark" : "sap_fiori_3");
    },

    _logout: function () {
      var oUi = this.getModel("ui");
      oUi.setProperty("/busy", true);
      session.logout().finally(function () {
        oUi.setProperty("/busy", false);
        this.getRouter().navTo("login", {}, true);
      }.bind(this));
    }
  });
});
