/// JWT RS256 verification using the existing OpenSSL libcrypto dependency.
module neko.platform.infrastructure.security.jwt;

import std.array : split;
import std.base64 : Base64URLNoPadding;
import std.json : JSONValue, JSONType, parseJSON;

@safe:

private extern(C) nothrow @nogc {
  void* BIO_new_mem_buf(const(void)* buf, int len);
  int BIO_free(void* bio);
  void* PEM_read_bio_PUBKEY(void* bio, void** key, void* callback, void* userdata);
  void EVP_PKEY_free(void* key);
  int EVP_PKEY_get_base_id(const(void)* key);
  int EVP_PKEY_get_bits(const(void)* key);
  void* EVP_MD_CTX_new();
  void EVP_MD_CTX_free(void* ctx);
  const(void)* EVP_sha256();
  int EVP_DigestVerifyInit(void* ctx, void** pctx, const(void)* md, void* engine, void* key);
  int EVP_PKEY_CTX_set_rsa_padding(void* ctx, int padding);
  int EVP_DigestVerify(void* ctx, const(ubyte)* sig, size_t siglen,
      const(ubyte)* data, size_t datalen);
}

/// Verify with an operator-provided RSA public key, never a token-provided key.
/// now is Unix time in seconds. No clock skew is allowed.
/// Claims are returned only after all checks succeed.
bool verifyRs256(string token, string publicKeyPem, string issuer,
    string audience, long now, out JSONValue claims) {
  if (token.length > 32_768 || publicKeyPem.length == 0 ||
      publicKeyPem.length > 32_768 || issuer.length == 0 ||
      audience.length == 0 || now < 0)
    return false;
  auto parts = token.split(".");
  if (parts.length != 3)
    return false;
  foreach (part; parts) {
    if (part.length == 0)
      return false;
    foreach (c; part)
      if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
            (c >= '0' && c <= '9') || c == '-' || c == '_'))
        return false;
  }
  try {
    auto header = parseJSON(Base64URLNoPadding.decode(parts[0]).idup.toChars);
    if (header.type != JSONType.object || !matches(header, "alg", "RS256") ||
        ("crit" in header) !is null || ("b64" in header) !is null)
      return false;
    auto signature = Base64URLNoPadding.decode(parts[2]);
    auto signedData = token[0 .. parts[0].length + 1 + parts[1].length];
    if (!verifySignature(publicKeyPem, signedData, signature))
      return false;
    auto payload = parseJSON(Base64URLNoPadding.decode(parts[1]).idup.toChars);
    if (payload.type != JSONType.object || !matches(payload, "iss", issuer))
      return false;
    auto aud = "aud" in payload;
    if (aud is null)
      return false;
    bool validAudience;
    if (aud.type == JSONType.string)
      validAudience = aud.str == audience;
    else if (aud.type == JSONType.array) {
      foreach (item; aud.array) {
        if (item.type != JSONType.string)
          return false;
        if (item.str == audience)
          validAudience = true;
      }
    }
    if (!validAudience)
      return false;
    auto exp = "exp" in payload;
    if (exp is null || exp.type != JSONType.integer || now >= exp.integer)
      return false;
    if (auto nbf = "nbf" in payload)
      if (nbf.type != JSONType.integer || now < nbf.integer)
        return false;
    claims = payload;
    return true;
  } catch (Exception) {
    return false;
  }
}

private string toChars(immutable(ubyte)[] bytes) @trusted {
  return cast(string) bytes;
}

private bool matches(ref JSONValue value, string name, string expected) {
  auto field = name in value;
  return field !is null && field.type == JSONType.string && field.str == expected;
}

/// Only RSA keys of 2048 bits or more; PKCS#1 v1.5 padding explicitly selected.
private bool verifySignature(string pem, string data, const(ubyte)[] sig) @trusted {
  auto bio = BIO_new_mem_buf(pem.ptr, cast(int) pem.length);
  if (bio is null)
    return false;
  scope(exit) BIO_free(bio);
  auto key = PEM_read_bio_PUBKEY(bio, null, null, null);
  if (key is null)
    return false;
  scope(exit) EVP_PKEY_free(key);
  enum rsaKeyType = 6; // OpenSSL EVP_PKEY_RSA
  enum pkcs1Padding = 1; // RSA_PKCS1_PADDING
  if (EVP_PKEY_get_base_id(key) != rsaKeyType || EVP_PKEY_get_bits(key) < 2048)
    return false;
  auto ctx = EVP_MD_CTX_new();
  if (ctx is null)
    return false;
  scope(exit) EVP_MD_CTX_free(ctx);
  void* pctx;
  if (EVP_DigestVerifyInit(ctx, &pctx, EVP_sha256(), null, key) != 1 ||
      pctx is null || EVP_PKEY_CTX_set_rsa_padding(pctx, pkcs1Padding) != 1)
    return false;
  return EVP_DigestVerify(ctx, sig.ptr, sig.length,
      cast(const(ubyte)*) data.ptr, data.length) == 1;
}

unittest {
  enum pem = "-----BEGIN PUBLIC KEY-----\n"
    ~ "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAq2VvDapX982lXT4c44oz\n"
    ~ "lj4mczCWMODftSsHGCVud6a75W3fr3J/Fjef8f9ImFUV2ZFe++6pZpf9vrfA/qHn\n"
    ~ "yLP+3Tj4yKMXxCu7M/LB8r2/hjIrRj9l6b2BD9ilRP7m2YtODiNdUtO+iyctMQTF\n"
    ~ "Ngvg4JrjsQ8dB/TZHkJ10c/VSDHEg6pNSFPfAtjwKGcEYd4du1YxRbWKfoD+gZuF\n"
    ~ "1+1ocGbGyZyisULcn4W6IlG1x+fBuyrvOrb8mPo4gPxiuPSDz3ZW0dp1TQF1S91M\n"
    ~ "jQkDF3zMbSGn0KhrAWXLnbhmIYAL7gNsx+ZwxbgwN36dmUqzBlbNhC2quhXw6/Ur\n"
    ~ "gQIDAQAB\n-----END PUBLIC KEY-----\n";
  enum token = "eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJodHRwczovL2lzc3Vlci5leGFtcGxlIiwiYXVkIjoibmVrbyIsInN1YiI6ImFsaWNlIiwiZXhwIjoyMDAwMDAwMDAwLCJuYmYiOjE5MDAwMDAwMDB9.mEXf5AXf9Axe2gy65cJA6C0JTEtHjnrjC2u8oBnAWTm0YrJZMkrCEZJmiaAntda4RyGQ29uXfdyHm0vk0YZS_edMvnDV2BJLLgVSgziL40wZbY4To4kFSXNhJsZ51IDPtq951vKNYcz7bJIJkaqQPiXWIxHp6YSJSxTdEsAQLdKAVk_ul0j5Dz3sHHuvqgZu5L8-qahsDDvbA5xpQQscEwk8cxQYnhweUnRvbfQ7r7oxoq6LdCAfwij9bc2CcwZvse7wRDMb8v-dHR_lM_fvEv-f87yN4lZlMOb1x9HLN0BHaNjA8oojocSNxMMbXq1Fm29qAXSG44nSoAccXDmnMQ";
  enum issuer = "https://issuer.example";
  enum now = 1_950_000_000L;
  JSONValue claims;
  assert(verifyRs256(token, pem, issuer, "neko", now, claims));
  assert(claims["sub"].str == "alice");
  assert(!verifyRs256(token, pem, "wrong", "neko", now, claims));
  assert(!verifyRs256(token, pem, issuer, "wrong", now, claims));
  assert(!verifyRs256(token, pem, issuer, "neko", 2_000_000_000L, claims));
  assert(!verifyRs256(token, pem, issuer, "neko", 1_899_999_999L, claims));
  assert(!verifyRs256(token, "bad key", issuer, "neko", now, claims));
  auto parts = token.split(".");
  assert(!verifyRs256(parts[0] ~ "." ~ parts[1] ~ ".A" ~ parts[2][1 .. $],
      pem, issuer, "neko", now, claims));
}
