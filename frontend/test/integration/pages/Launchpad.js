sap.ui.define([
  "sap/ui/test/Opa5",
  "sap/ui/test/actions/Press"
], function (Opa5, Press) {
  "use strict";

  var sViewName = "Launchpad";

  Opa5.createPageObjects({
    onTheLaunchpad: {
      actions: {
        iPressTheServicesTile: function () {
          return this.waitFor({
            id: "tileServices",
            viewName: sViewName,
            actions: new Press(),
            errorMessage: "No services tile on the launchpad"
          });
        }
      },
      assertions: {
        iSeeTheTiles: function () {
          return this.waitFor({
            id: ["tileServices", "tileTransfers", "tileDomain"],
            viewName: sViewName,
            success: function () {
              Opa5.assert.ok(true, "The launchpad shows its tiles");
            },
            errorMessage: "The launchpad tiles are missing"
          });
        }
      }
    }
  });
});
