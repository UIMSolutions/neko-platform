/*global QUnit */
sap.ui.define([
  "sap/ui/test/opaQunit",
  "./pages/Login",
  "./pages/Launchpad",
  "./pages/ServiceList",
  "./pages/ServiceDetail"
], function (opaTest) {
  "use strict";

  QUnit.module("Navigation");

  opaTest("The login page is shown without a session", function (Given, When, Then) {
    Given.iStartMyApp({ signedOut: true });
    Then.onTheLoginPage.iSeeTheLoginPage();
  });

  opaTest("Signing in opens the launchpad", function (Given, When, Then) {
    // The mock server has no /login: the UI signs in in demo mode.
    When.onTheLoginPage.iSignInAs("tester", "secret");
    Then.onTheLaunchpad.iSeeTheTiles();
  });

  opaTest("The services tile opens the catalogue", function (Given, When, Then) {
    When.onTheLaunchpad.iPressTheServicesTile();
    Then.onTheServiceList.iSeeServices(3);
  });

  opaTest("Pressing a service opens it in a second column", function (Given, When, Then) {
    When.onTheServiceList.iPressTheService("management");
    Then.onTheServiceDetailPage.iSeeTheTitle("management");
    Then.onTheServiceDetailPage.iSeeTheLayout("TwoColumnsMidExpanded");
  });

  opaTest("Closing the column returns to the catalogue", function (Given, When, Then) {
    When.onTheServiceDetailPage.iCloseTheColumn();
    Then.onTheServiceDetailPage.iSeeTheLayout("OneColumn");
    Then.onTheServiceList.iSeeServices(3);
    Then.iTeardownMyUIComponent();
  });
});
