sap.ui.define([
  "sap/ui/test/Opa5"
], function (Opa5) {
  "use strict";

  return Opa5.extend("neko.platform.test.integration.arrangements.Startup", {
    /** Start the component in an iframe-free container (data from the mock server). */
    iStartMyApp: function (oOptions) {
      oOptions = oOptions || {};
      if (oOptions.signedOut) {
        try {
          window.sessionStorage.removeItem("neko.platform.session");
        } catch (e) { /* storage blocked */ }
      }
      this.iStartMyUIComponent({
        componentConfig: { name: "neko.platform", async: true },
        hash: oOptions.hash || "",
        autoWait: true
      });
    }
  });
});
