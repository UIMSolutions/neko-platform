sap.ui.define([
  "sap/ui/test/Opa5",
  "sap/ui/test/actions/Press",
  "sap/ui/test/matchers/Properties"
], function (Opa5, Press, Properties) {
  "use strict";

  var sViewName = "ServiceDetail";

  Opa5.createPageObjects({
    onTheServiceDetailPage: {
      actions: {
        iCloseTheColumn: function () {
          return this.waitFor({
            id: "closeButton",
            viewName: sViewName,
            actions: new Press(),
            errorMessage: "No close button on the detail column"
          });
        }
      },
      assertions: {
        iSeeTheTitle: function (sName) {
          return this.waitFor({
            id: "serviceTitle",
            viewName: sViewName,
            matchers: new Properties({ text: sName }),
            success: function () {
              Opa5.assert.ok(true, "Detail column of " + sName + " is shown");
            },
            errorMessage: "Detail column of " + sName + " not shown"
          });
        },
        iSeeTheLayout: function (sLayout) {
          return this.waitFor({
            controlType: "sap.f.FlexibleColumnLayout",
            viewName: "Shell",
            matchers: new Properties({ layout: sLayout }),
            success: function () {
              Opa5.assert.ok(true, "The column layout is " + sLayout);
            },
            errorMessage: "The column layout is not " + sLayout
          });
        }
      }
    }
  });
});
