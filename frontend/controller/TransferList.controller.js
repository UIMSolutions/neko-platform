sap.ui.define([
  "neko/platform/controller/BaseController",
  "neko/platform/model/models",
  "sap/m/MessageBox",
  "sap/m/library"
], function (BaseController, models, MessageBox, mobileLibrary) {
  "use strict";

  var URLHelper = mobileLibrary.URLHelper;

  return BaseController.extend("neko.platform.controller.TransferList", {
    onInit: function () {
      var oRouter = this.getRouter();
      oRouter.getRoute("transfers").attachPatternMatched(this._onListMatched, this);
      oRouter.getRoute("transfer").attachPatternMatched(this._onItemMatched, this);
      oRouter.getRoute("transferDocument").attachPatternMatched(this._onItemMatched, this);
      this.subscribeRefresh(this._refresh);
    },

    onExit: function () {
      this.unsubscribeRefresh(this._refresh);
    },

    _onListMatched: function () {
      this.getModel("ui").setProperty("/selectedTransfer", "");
      switch (this.takePendingAction()) {
        case "export": this.onOpenExport(); break;
        case "import": this.onOpenImport(); break;
        default: break;
      }
    },

    _onItemMatched: function (oEvent) {
      this.getModel("ui").setProperty("/selectedTransfer", decodeURIComponent(oEvent.getParameter("arguments").id));
    },

    _refresh: function () {
      var oBinding = this.byId("transfersTable").getBinding("items");
      if (oBinding) {
        oBinding.refresh();
      }
    },

    onTransferPress: function (oEvent) {
      var sId = oEvent.getSource().getBindingContext().getProperty("ID");
      this.getRouter().navTo("transfer", {
        id: encodeURIComponent(sId),
        layout: this.getHelper().getNextUIState(1).layout
      });
    },

    // ── Export ──────────────────────────────────────────────────────────────

    onOpenExport: function () {
      var oUi = this.getModel("ui");
      var oContext = this.getView().getBindingContext(); // Overview, inherited from the shell
      if (!oContext) {
        return;
      }
      // A collection is not primitive: getProperty/requestProperty refuse it, requestObject works.
      oContext.requestObject("ExportTargets").then(function (aTargets) {
        aTargets = aTargets || [];
        oUi.setProperty("/exportTargets", aTargets.map(function (s) { return { key: s }; }));
        oUi.setProperty("/exportForm", models.emptyExportForm(aTargets[0]));
        return this.openDialog("ExportPackageDialog");
      }.bind(this)).catch(this.showError.bind(this));
    },

    onConfirmExport: function () {
      var oForm = this.getModel("ui").getProperty("/exportForm");
      this.withBusy(this.callAction("ExportPackage", {
        Name: oForm.Name,
        TargetDomain: oForm.TargetDomain,
        Payload: oForm.Payload
      })).then(function (oTransfer) {
        this.closeDialog("ExportPackageDialog");
        this.publishRefresh();
        MessageBox.success(this.getText("export.success", [oTransfer.Name, oTransfer.TargetDomain]), {
          actions: [this.getText("transfers.download"), MessageBox.Action.CLOSE],
          emphasizedAction: this.getText("transfers.download"),
          onClose: function (sAction) {
            if (sAction === this.getText("transfers.download")) {
              URLHelper.redirect(this.packageUrl(oTransfer.ID), true);
            }
          }.bind(this)
        });
      }.bind(this)).catch(function () { /* reported by withBusy */ });
    },

    // ── Import ──────────────────────────────────────────────────────────────

    onOpenImport: function () {
      this.getModel("ui").setProperty("/importForm", models.emptyImportForm());
      this.openDialog("ImportPackageDialog").then(function () {
        this.byId("importFile").clear();
      }.bind(this)).catch(this.showError.bind(this));
    },

    onImportFileChange: function (oEvent) {
      var oFile = (oEvent.getParameter("files") || [])[0];
      if (!oFile) {
        return;
      }
      var oUi = this.getModel("ui");
      var oReader = new FileReader();
      oReader.onload = function () {
        oUi.setProperty("/importForm/FileName", oFile.name);
        oUi.setProperty("/importForm/Document", oReader.result);
      };
      oReader.onerror = function () {
        this.showError(oReader.error);
      }.bind(this);
      oReader.readAsText(oFile);
    },

    onConfirmImport: function () {
      var sDocument = this.getModel("ui").getProperty("/importForm/Document");
      this.withBusy(this.callAction("ImportPackage", { Document: sDocument }), "import.success")
        .then(function () {
          this.closeDialog("ImportPackageDialog");
        }.bind(this))
        .catch(function () { /* reported by withBusy; a refused package is still listed as rejected */ })
        .finally(this.publishRefresh.bind(this));
    }
  });
});
