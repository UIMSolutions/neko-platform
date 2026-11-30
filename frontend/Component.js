sap.ui.define([
  "sap/ui/core/UIComponent",
  "sap/ui/Device",
  "neko/platform/model/models",
  "neko/platform/model/session",
  "sap/f/FlexibleColumnLayoutSemanticHelper",
  "sap/f/library",
  "neko/platform/routing/Router"
], function (UIComponent, Device, models, session, SemanticHelper, fLibrary) {
  "use strict";

  return UIComponent.extend("neko.platform.Component", {
    metadata: {
      manifest: "json",
      interfaces: ["sap.ui.core.IAsyncContentCreation"]
    },

    init: function () {
      UIComponent.prototype.init.apply(this, arguments);
      session.restore();
      this.setModel(models.createDeviceModel(), "device");
      this.setModel(models.createViewModel(), "ui");
      this.setModel(session.getModel(), "session");
      this.getRouter().initialize();
    },

    /** Called by the shell once its FlexibleColumnLayout exists. */
    setFlexibleColumnLayout: function (oFcl) {
      this._oFcl = oFcl;
    },

    /** Semantic helper of the shell's column layout (next/current layout, column actions). */
    getHelper: function () {
      var LayoutType = fLibrary.LayoutType;
      return SemanticHelper.getInstanceFor(this._oFcl, {
        defaultTwoColumnLayoutType: LayoutType.TwoColumnsMidExpanded,
        defaultThreeColumnLayoutType: LayoutType.ThreeColumnsMidExpanded,
        maxColumnsCount: 3
      });
    },

    /** "sapUiSizeCompact" on desktop, "sapUiSizeCozy" on touch devices. */
    getContentDensityClass: function () {
      if (this._sDensity === undefined) {
        this._sDensity = Device.support.touch ? "sapUiSizeCozy" : "sapUiSizeCompact";
      }
      return this._sDensity;
    }
  });
});
