/*global QUnit */
sap.ui.define([
  "neko/platform/model/session"
], function (session) {
  "use strict";

  QUnit.module("session", {
    beforeEach: function () {
      session.expire();
    },
    afterEach: function () {
      session.expire();
    }
  });

  QUnit.test("initials of a user name", function (assert) {
    assert.strictEqual(session._initialsOf("jane.doe"), "JD");
    assert.strictEqual(session._initialsOf("admin"), "AD");
    assert.strictEqual(session._initialsOf("max mustermann"), "MM");
  });

  QUnit.test("sign-in without credentials is refused locally", function (assert) {
    return session.login("", "").then(function () {
      assert.ok(false, "must not sign in");
    }, function (oError) {
      assert.strictEqual(oError.code, "missing");
      assert.notOk(session.isSignedIn());
    });
  });

  QUnit.test("an accepted sign-in survives a restore, expire forgets it", function (assert) {
    session._accept("jane", true);
    session.restore();
    assert.ok(session.isSignedIn());
    assert.strictEqual(session.getModel().getProperty("/initials"), "JA");
    session.expire();
    session.restore();
    assert.notOk(session.isSignedIn());
  });
});
