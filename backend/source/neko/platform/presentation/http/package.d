/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
/// General HTTP adapters: security headers, authorization guard, health and
/// info endpoints, error rendering.
module neko.platform.presentation.http;

public import neko.platform.presentation.http.accounts;
public import neko.platform.presentation.http.monitor;
public import neko.platform.presentation.http.firewall;

import std.algorithm : among, startsWith;
import std.datetime.systime : Clock;
import std.json : JSONValue, JSONType;
import neko.platform.infrastructure.security.jwt : verifyRs256;
import vibe.http.router : URLRouter;
import vibe.http.server : HTTPServerRequest, HTTPServerResponse;
import vibe.http.common : HTTPMethod;
import vibe.data.json;
import neko.platform.domain;
import neko.platform.infrastructure;

@safe:

/// Build an identity exclusively from already verified claims.
private bool verifiedIdentity(ref JSONValue claims, out RequestIdentity identity) {
  if (claims.type != JSONType.object)
    return false;
  auto subject = "sub" in claims;
  if (subject is null || subject.type != JSONType.string ||
      subject.str.length == 0 || subject.str.length > 512)
    return false;
  identity.user = subject.str;
  identity.fromToken = true;
  if (auto scopes = "scope" in claims)
    if (scopes.type == JSONType.array)
      foreach (entry; (() @trusted => scopes.array.dup)())
        if (entry.type == JSONType.string)
          identity.scopes ~= entry.str;
  return true;
}

/// The caller of a request; verified mode uses only server-side context.
RequestIdentity identityOf(scope HTTPServerRequest req) {
  if (req.contextValue("neko.authenticationMode") == "verified-jwt") {
    RequestIdentity identity;
    auto cached = req.contextValue("neko.verifiedClaims");
    if (cached.length) {
      import std.json : parseJSON;
      try {
        auto claims = parseJSON(cached);
        if (verifiedIdentity(claims, identity))
          return identity;
      } catch (Exception) {}
    }
    return RequestIdentity.init;
  }
  return resolveIdentity(req.headers.get("Authorization", ""), req.headers.get("X-User-Id", ""));
}

/// For vibe.web `@before!actorOf("actor")`.
string actorOf(scope HTTPServerRequest req, scope HTTPServerResponse res) {
  return identityOf(req).user;
}

/// Write `{"error": {"code", "message"}}` (also the OData error format).
void writeError(scope HTTPServerResponse res, int status, string code, string message) {
  auto body = Json.emptyObject;
  body["error"] = Json(["code": Json(code), "message": Json(message)]);
  res.writeJsonBody(body, status);
}

class SecurityMiddleware {
  private string[] apiPrefixes;
  private bool enforceScopes;
  private string adminScope;
  private bool verifiedJwt;
  private string jwtIssuer, jwtAudience, jwtPublicKeyPem;

  this(const PlatformConfig config) {
    apiPrefixes = [config.restPath, config.odataPath, "/api/"];
    enforceScopes = config.enforceScopes;
    adminScope = config.adminScope;
    verifiedJwt = config.authenticationMode == "verified-jwt";
    jwtIssuer = config.jwtIssuer;
    jwtAudience = config.jwtAudience;
    jwtPublicKeyPem = config.jwtPublicKeyPem;
  }

  void registerRoutes(URLRouter router) {
    router.any("*", &handle);
  }

  bool isApi(string path) const {
    foreach (prefix; apiPrefixes)
      if (path.startsWith(prefix))
        return true;
    return false;
  }

  /// Sets headers; rejects modifying API calls without admin scope (if enforced).
  /// Not writing a response lets the router continue with the next handler.
  void handle(HTTPServerRequest req, HTTPServerResponse res) {
    auto api = isApi(req.requestPath.toString);
    res.headers["Content-Security-Policy"] = api ? apiContentSecurityPolicy : uiContentSecurityPolicy;
    res.headers["X-Content-Type-Options"] = "nosniff";
    res.headers["X-Frame-Options"] = "DENY";
    // UI pages: same-origin, so browsers keep sending a real Origin header on
    // form posts (with no-referrer they send "Origin: null"), which the web
    // pages check against cross-site requests. Nothing leaks to other sites.
    res.headers["Referrer-Policy"] = api ? "no-referrer" : "same-origin";
    if (api)
      res.headers["Cache-Control"] = "no-store";

    // In verified mode, authenticate every API request before legacy identity
    // extraction can run. Never trust a client-supplied identity header.
    if (api && verifiedJwt) {
      req.setContextValue("neko.authenticationMode", "verified-jwt");
      req.setContextValue("neko.verifiedClaims", "");
      auto authorization = req.headers.get("Authorization", "");
      JSONValue claims;
      if (!authorization.startsWith("Bearer ") ||
          !verifyRs256(authorization[7 .. $], jwtPublicKeyPem, jwtIssuer,
            jwtAudience, Clock.currTime.toUnixTime(), claims)) {
        res.headers["WWW-Authenticate"] = "Bearer";
        writeError(res, 401, "Unauthorized", "A valid bearer token is required");
        return;
      }
      RequestIdentity identity;
      if (!verifiedIdentity(claims, identity)) {
        res.headers["WWW-Authenticate"] = "Bearer";
        writeError(res, 401, "Unauthorized", "A valid subject is required");
        return;
      }
      // The exact configured scope is required, not a suffix match.
      if (!req.method.among(HTTPMethod.GET, HTTPMethod.HEAD, HTTPMethod.OPTIONS)) {
        bool allowed;
        foreach (entry; identity.scopes)
          if (entry == adminScope)
            allowed = true;
        if (!allowed) {
          writeError(res, 403, "Forbidden", "The configured admin scope is required");
          return;
        }
      }
      req.setContextValue("neko.verifiedClaims", claims.toString());
      return;
    }
    if (api && enforceScopes && !req.method.among(HTTPMethod.GET, HTTPMethod.HEAD, HTTPMethod.OPTIONS)) {
      auto identity = identityOf(req);
      if (!identity.hasScope(adminScope))
        writeError(res, 403, "Forbidden", "The " ~ adminScope ~ " scope is required for this operation");
    }
  }
}

private struct ProbeResponse {
  int code;
  string body;
}

private ProbeResponse readinessResponse(bool ready) {
  return ready
    ? ProbeResponse(200, `{"check":"readiness","status":"UP","ready":true}`)
    : ProbeResponse(503, `{"check":"readiness","status":"DOWN","ready":false}`);
}

unittest {
  import std.json : parseJSON;
  foreach (ready; [false, true]) {
    auto response = readinessResponse(ready);
    assert(response.code == (ready ? 200 : 503));
    auto body = parseJSON(response.body);
    assert(body["check"].str == "readiness");
    assert(body["status"].str == (ready ? "UP" : "DOWN"));
    assert(body["ready"].type == (ready ? JSONType.true_ : JSONType.false_));
  }
}

/// Keep the original text probe alongside the JSON probes.
class Health_Controller {
  private PlatformConfig config;
  private SecurityDomain domain;

  this(PlatformConfig config, SecurityDomain domain) {
    this.config = config;
    this.domain = domain;
  }

  void registerRoutes(URLRouter router) {
    router.get("/health", &health);
    router.get("/health/live", &live);
    router.get("/health/ready", &ready);
    router.get("/api/v1/info", &info);
  }

  void health(HTTPServerRequest req, HTTPServerResponse res) {
    res.writeBody("ok " ~ domain.label, "text/plain; charset=utf-8");
  }

  void live(HTTPServerRequest req, HTTPServerResponse res) {
    res.headers["Cache-Control"] = "no-store";
    res.writeBody(`{"check":"liveness","status":"UP"}`, 200, "application/json");
  }

  void ready(HTTPServerRequest req, HTTPServerResponse res) {
    auto response = readinessResponse(config.readiness);
    res.headers["Cache-Control"] = "no-store";
    res.writeBody(response.body, response.code, "application/json");
  }

  void info(HTTPServerRequest req, HTTPServerResponse res) {
    auto body = config.toJson(domain);
    body["canExport"] = domain.canExport;
    body["canImport"] = domain.canImport;
    res.writeJsonBody(body);
  }
}

unittest {
  import std.json : parseJSON;
  RequestIdentity identity;
  auto claims = parseJSON(`{"sub":"stable-id","user_name":"display-name","scope":["neko.Admin"]}`);
  assert(verifiedIdentity(claims, identity));
  assert(identity.user == "stable-id" && identity.fromToken);
  assert(identity.scopes == ["neko.Admin"]);
  claims = parseJSON(`{"user_name":"unverified-fallback"}`);
  assert(!verifiedIdentity(claims, identity));
  claims = parseJSON(`{"sub":""}`);
  assert(!verifiedIdentity(claims, identity));
}
