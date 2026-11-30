sap.ui.define([
  "sap/ui/model/json/JSONModel",
  "sap/ui/Device"
], function (JSONModel, Device) {
  "use strict";

  return {
    createDeviceModel: function () {
      var oModel = new JSONModel(Device);
      oModel.setDefaultBindingMode("OneWay");
      return oModel;
    },

    /** View state shared by all views (busy flags, edit mode, dialog forms). */
    createViewModel: function () {
      return new JSONModel({
        busy: false,
        editMode: false,
        // shell: FlexibleColumnLayout state, side navigation, theme
        layout: "OneColumn",
        actionButtons: { midColumn: {}, endColumn: {} },
        sideExpanded: !Device.system.phone,
        navKey: "home",
        dark: false,
        // a launchpad tile asked the target page to open a dialog ("register", "export", "import")
        pendingAction: "",
        transferDocument: { loading: false, text: "", error: "" },
        register: {},
        exportForm: {},
        importForm: {}
      });
    },

    emptyRegisterForm: function () {
      return { Name: "", Description: "", Classification: "", BaseUrl: "", HealthPath: "/health", Activate: true };
    },

    emptyExportForm: function (sTarget) {
      return { Name: "", TargetDomain: sTarget || "", Payload: "" };
    },

    emptyImportForm: function () {
      return { FileName: "", Document: "" };
    }
  };
});
