/// Locally provisioned RSA JSON Web Key Set (RFC 7517/7518).
module neko.platform.infrastructure.security.jwks;

import std.array : split;
import std.base64 : Base64, Base64URLNoPadding;
import std.json : JSONValue, JSONType, parseJSON;
import neko.platform.infrastructure.security.jwt : verifyRs256;

@safe:

private string field(ref JSONValue obj, string name) {
  auto value = name in obj;
  return value !is null && value.type == JSONType.string ? value.str : "";
}

private bool base64url(string value) {
  if (!value.length) return false;
  foreach (c; value)
    if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
          (c >= '0' && c <= '9') || c == '-' || c == '_'))
      return false;
  return true;
}

private ubyte[] der(ubyte tag, const(ubyte)[] bytes) {
  ubyte[] result = [tag];
  size_t n = bytes.length;
  if (n < 128)
    result ~= cast(ubyte)n;
  else {
    ubyte[] lengthBytes;
    while (n) {
      lengthBytes = [cast(ubyte)(n & 255)] ~ lengthBytes;
      n >>= 8;
    }
    result ~= cast(ubyte)(128 | lengthBytes.length);
    result ~= lengthBytes;
  }
  result ~= bytes;
  return result;
}

private ubyte[] integerDer(const(ubyte)[] bytes) {
  if (bytes[0] & 128)
    return der(2, [cast(ubyte)0] ~ bytes);
  return der(2, bytes);
}

/// Encode public RSA parameters as standard SubjectPublicKeyInfo PEM.
private string rsaPem(string modulus, string exponent) {
  if (modulus.length > 1366 || exponent.length > 11 ||
      !base64url(modulus) || !base64url(exponent))
    throw new Exception("Invalid RSA JWK encoding");
  auto n = Base64URLNoPadding.decode(modulus);
  auto e = Base64URLNoPadding.decode(exponent);
  if (n.length < 256 || n.length > 1024 || !e.length || e.length > 8 ||
      n[0] == 0 || e[0] == 0 || !(n[$-1] & 1) || !(e[$-1] & 1) ||
      (e.length == 1 && e[0] < 3) || (n.length == 256 && !(n[0] & 128)))
    throw new Exception("Invalid RSA JWK parameters");
  auto rsa = der(48, integerDer(n) ~ integerDer(e));
  immutable ubyte[] algorithm = [0x30,0x0d,0x06,0x09,0x2a,0x86,0x48,
      0x86,0xf7,0x0d,0x01,0x01,0x01,0x05,0x00];
  auto spki = der(48, algorithm ~ der(3, [cast(ubyte)0] ~ rsa));
  auto encoded = Base64.encode(spki);
  string pem = "-----BEGIN PUBLIC KEY-----\n";
  for (size_t i; i < encoded.length; i += 64) {
    auto end = i + 64 < encoded.length ? i + 64 : encoded.length;
    pem ~= encoded[i .. end].idup ~ "\n";
  }
  return pem ~ "-----END PUBLIC KEY-----\n";
}

/// A read-only snapshot of an operator-provided, issuer-specific key set.
final class LocalJwks {
  private string[string] keys;
  private string issuer;

  this(string document, string issuer) {
    if (!issuer.length || document.length > 262_144)
      throw new Exception("Invalid JWKS configuration");
    this.issuer = issuer;
    auto root = parseJSON(document);
    if (root.type != JSONType.object)
      throw new Exception("JWKS must be an object");
    auto list = "keys" in root;
    if (list is null || list.type != JSONType.array)
      throw new Exception("JWKS keys array required");
    auto entries = (() @trusted => list.array.dup)();
    if (entries.length > 128)
      throw new Exception("Too many JWKs");
    foreach (entry; entries) {
      if (entry.type != JSONType.object)
        throw new Exception("Invalid JWK");
      if (field(entry, "kty") != "RSA")
        continue;
      if (("alg" in entry) !is null && field(entry, "alg") != "RS256")
        continue;
      if (("use" in entry) !is null && field(entry, "use") != "sig")
        continue;
      if (auto ops = "key_ops" in entry) {
        if (ops.type != JSONType.array)
          throw new Exception("Invalid key_ops");
        bool verify;
        foreach (op; (() @trusted => ops.array.dup)())
          if (op.type == JSONType.string && op.str == "verify") verify = true;
        if (!verify) continue;
      }
      auto kid = field(entry, "kid");
      if (!kid.length || kid.length > 256 || (kid in keys) !is null)
        throw new Exception("Missing or duplicate JWK kid");
      keys[kid] = rsaPem(field(entry, "n"), field(entry, "e"));
    }
    if (!keys.length)
      throw new Exception("No usable RSA signing keys");
  }

  size_t count() const { return keys.length; }

  /// Unknown/missing kid fails closed; no network or token-supplied key lookup.
  bool verify(string token, string audience, long now, out JSONValue claims) {
    claims = JSONValue.init;
    if (token.length > 32_768) return false;
    try {
      auto parts = token.split(".");
      if (parts.length != 3 || !base64url(parts[0])) return false;
      auto bytes = Base64URLNoPadding.decode(parts[0]).idup;
      auto header = parseJSON((() @trusted => cast(string)bytes)());
      if (header.type != JSONType.object || field(header, "alg") != "RS256")
        return false;
      auto kid = field(header, "kid");
      if (auto pem = kid in keys)
        return verifyRs256(token, *pem, issuer, audience, now, claims);
    } catch (Exception) {}
    return false;
  }
}

unittest {
  import std.exception : assertThrown;
  assertThrown(new LocalJwks("{}", "issuer"));
  assertThrown(new LocalJwks(`{"keys":[]}`, "issuer"));
  assertThrown(new LocalJwks(`{"keys":[{"kty":"RSA","kid":"a","n":"AQ","e":"AQAB"}]}`, "issuer"));
  assert(der(2, [cast(ubyte)1]) == [2,1,1]);
  assert(integerDer([cast(ubyte)128]) == [2,2,0,128]);
  ubyte[] modulus = new ubyte[256];
  modulus[0] = 128;
  modulus[$-1] = 1;
  auto n = Base64URLNoPadding.encode(modulus).idup;
  auto entry = `{"kty":"RSA","kid":"test","n":"` ~ n ~ `","e":"AQAB"}`;
  auto provider = new LocalJwks(`{"keys":[` ~ entry ~ "]}", "issuer");
  assert(provider.count == 1);
  assertThrown(new LocalJwks(`{"keys":[` ~ entry ~ "," ~ entry ~ "]}", "issuer"));
  JSONValue claims;
  assert(!provider.verify("garbage", "audience", 1, claims));
  auto header = Base64URLNoPadding.encode(cast(const(ubyte)[]) `{"alg":"RS256","kid":"unknown"}`).idup;
  assert(!provider.verify(header ~ ".e30.AQ", "audience", 1, claims));
}
