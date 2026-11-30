sap.ui.define([
  "neko/platform/controller/BaseController",
  "neko/platform/model/models",
  "sap/ui/model/Filter",
  "sap/ui/model/FilterOperator"
], function (BaseController, models, Filter, FilterOperator) {
  "use strict";

  return BaseController.extend("neko.platform.controller.ServiceList", {
    onInit: function () {
      var oRouter = this.getRouter();
      oRouter.getRoute("services").attachPatternMatched(this._onListMatched, this);
      oRouter.getRoute("service").attachPatternMatched(this._onItemMatched, this);
      this.subscribeRefresh(this._refresh);
    },

    onExit: function () {
      this.unsubscribeRefresh(this._refresh);
    },

    _onListMatched: function () {
      this.getModel("ui").setProperty("/selectedService", "");
      if (this.takePendingAction() === "register") {
        this.onOpenRegister();
      }
    },

    _onItemMatched: function (oEvent) {
      this.getModel("ui").setProperty("/selectedService", decodeURIComponent(oEvent.getParameter("arguments").id));
    },

    _refresh: function () {
      var oBinding = this.byId("servicesTable").getBinding("items");
      if (oBinding) {
        oBinding.refresh();
      }
    },

    onFilterServices: function () {
      var aFilters = [];
      var sQuery = this.byId("serviceSearch").getValue();
      var sStatus = this.byId("statusFilter").getSelectedKey();
      if (sQuery) {
        aFilters.push(new Filter("Name", FilterOperator.Contains, sQuery));
      }
      if (sStatus) {
        aFilters.push(new Filter("Status", FilterOperator.EQ, sStatus));
      }
      this.byId("servicesTable").getBinding("items").filter(aFilters);
    },

    onServicePress: function (oEvent) {
      var sId = oEvent.getSource().getBindingContext().getProperty("ID");
      this.getRouter().navTo("service", {
        id: encodeURIComponent(sId),
        layout: this.getHelper().getNextUIState(1).layout
      });
    },

    // ── Register ────────────────────────────────────────────────────────────

    onOpenRegister: function () {
      this.getModel("ui").setProperty("/register", models.emptyRegisterForm());
      this.openDialog("RegisterServiceDialog").catch(this.showError.bind(this));
    },

    onConfirmRegister: function () {
      var oForm = this.getModel("ui").getProperty("/register");
      var oBinding = this.byId("servicesTable").getBinding("items");
      var oContext = oBinding.create({
        Name: oForm.Name.trim(),
        Description: oForm.Description,
        Classification: oForm.Classification,
        BaseUrl: oForm.BaseUrl,
        HealthPath: oForm.HealthPath
      });

      var oDone = oContext.created().then(function () {
        if (oForm.Activate) {
          return this.callAction("ActivateService", { ID: oContext.getProperty("ID") });
        }
        return undefined;
      }.bind(this));

      this.withBusy(oDone, "register.success").then(function () {
        this.closeDialog("RegisterServiceDialog");
        this.publishRefresh();
      }.bind(this)).catch(function () {
        // A failed POST leaves a transient row behind; discard it.
        if (oContext.isTransient && oContext.isTransient()) {
          oContext.delete().catch(function () { /* already gone */ });
        }
      });
    }
  });
});
