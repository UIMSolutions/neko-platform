/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
/// Pure domain services: the security-domain rules of the platform.
module neko.platform.domain.services.policies.transfer;

import std.digest : toHexString, LetterCase;
import std.digest.sha : sha256Of;
import neko.platform.domain.entities;
import neko.platform.domain.enumerations;
import neko.platform.domain.exceptions;

@safe:


/// One-way transfer rules ("no write-down"): data only moves to higher domains.
struct TransferPolicy {
  SecurityDomain platformDomain;

  void requireExportTo(SecurityDomain target) const {
    if (platformDomain > SecurityDomain.max || target > SecurityDomain.max)
      throw new PolicyViolationException("Unknown export domain");
    if (!platformDomain.canExport)
      throw new PolicyViolationException("Export is disabled in the " ~ platformDomain.label ~ " domain");
    if (!platformDomain.canExportTo(target))
      throw new PolicyViolationException("Data may only be exported to a higher domain (from "
          ~ platformDomain.label ~ " to " ~ target.label ~ " is a downward or lateral flow)");
  }

  /// Validates an inbound package; throws on any violation, including tampering.
  void requireImportable(const TransferPackage pkg) const {
    if (platformDomain > SecurityDomain.max || pkg.sourceDomain > SecurityDomain.max
        || pkg.targetDomain > SecurityDomain.max)
      throw new PolicyViolationException("Unknown import domain");
    if (!platformDomain.canImport)
      throw new PolicyViolationException("Import is disabled in the " ~ platformDomain.label ~ " domain");
    if (pkg.targetDomain != platformDomain)
      throw new PolicyViolationException("Package is addressed to the " ~ pkg.targetDomain.label
          ~ " domain, this is " ~ platformDomain.label);
    if (!platformDomain.canImportFrom(pkg.sourceDomain))
      throw new PolicyViolationException("Packages from the " ~ pkg.sourceDomain.label
          ~ " domain cannot be imported into " ~ platformDomain.label);
    if (pkg.checksum != seal(pkg))
      throw new IntegrityException("Checksum mismatch: package '" ~ pkg.id.value ~ "' was modified in transit");
  }

  /// SHA-256 over every field that must not change between export and import.
  /// A length prefix per field prevents ambiguity ("ab"+"c" vs. "a"+"bc").
  static string seal(const TransferPackage pkg) {
    import std.conv : to;

    string canonical;
    foreach (part; [pkg.id.value, pkg.name, pkg.sourceDomain.label, pkg.targetDomain.label,
        pkg.createdBy, pkg.payload])
      canonical ~= part.length.to!string ~ ":" ~ part ~ ";";
    return sha256Of(canonical).toHexString!(LetterCase.lower).idup;
  }
}
///
unittest {
  TransferPackage pkg;
  pkg.id = "t1";
  pkg.name = "report";
  pkg.sourceDomain = SecurityDomain.open;
  pkg.targetDomain = SecurityDomain.confidential;
  pkg.payload = `{"a":1}`;
  pkg.checksum = TransferPolicy.seal(pkg);

  TransferPolicy(SecurityDomain.open).requireExportTo(SecurityDomain.confidential);
  TransferPolicy(SecurityDomain.confidential).requireImportable(pkg);

  // downward export
  bool refused;
  refused = false;
  try
    TransferPolicy(SecurityDomain.confidential).requireExportTo(SecurityDomain.open);
  catch (PolicyViolationException)
    refused = true;
  assert(refused);

  // wrong recipient
  refused = false;
  try
    TransferPolicy(SecurityDomain.secret).requireImportable(pkg);
  catch (PolicyViolationException)
    refused = true;
  assert(refused);

  // tampered payload
  pkg.payload = `{"a":2}`;
  bool tampered;
  tampered = false;
  try
    TransferPolicy(SecurityDomain.confidential).requireImportable(pkg);
  catch (IntegrityException)
    tampered = true;
  assert(tampered);
}

/// Metadata supplied by a verified one-way channel, separate from neko-transfer/1.
struct ChannelManifest {
  import neko.platform.domain.types.id : TransferId;

  TransferId id;
  SecurityDomain source;
  SecurityDomain target;
  SecurityDomain classification;
  string sourceTenant;
  string targetTenant;
  string contentType;
  ulong plaintextBytes;
  long expiresAtUnix;
}

/// One explicit route per trusted channel, tenant pair and media type.
/// A successful check returns the minimum classification for local storage.
struct TransferRoute {
  SecurityDomain source;
  SecurityDomain target;
  string sourceTenant;
  string targetTenant;
  string contentType;
  ulong maxBytes;

  SecurityDomain requireInbound(SecurityDomain localDomain, const ChannelManifest m,
      ulong actualBytes, long nowUnix) const {
    import std.ascii : isAlphaNum;

    TransferPolicy(source).requireExportTo(target);
    if (target != localDomain || m.source != source || m.target != target)
      throw new PolicyViolationException("Transfer channel mismatch");
    if (m.classification > source)
      throw new PolicyViolationException("Classification exceeds the source domain");
    if (!sourceTenant.length || !targetTenant.length ||
        m.sourceTenant != sourceTenant || m.targetTenant != targetTenant)
      throw new PolicyViolationException("Transfer tenant mapping denied");
    if (!contentType.length || m.contentType != contentType)
      throw new PolicyViolationException("Transfer content type denied");
    if (!actualBytes || actualBytes > maxBytes || actualBytes != m.plaintextBytes)
      throw new PolicyViolationException("Invalid transfer size");
    if (nowUnix < 0 || m.expiresAtUnix <= nowUnix)
      throw new PolicyViolationException("Invalid transfer lifetime");
    if (!m.id.isAssigned || m.id.value.length > 64)
      throw new PolicyViolationException("Invalid channel transfer ID");
    foreach (char c; m.id.value)
      if (!isAlphaNum(c) && c != '-')
        throw new PolicyViolationException("Invalid channel transfer ID");
    return target;
  }
}

unittest {
  import std.exception : assertThrown;
  import neko.platform.domain.types.id : TransferId;
  alias D = SecurityDomain;
  foreach (i; 0 .. 5) {
    foreach (j; 0 .. 5) {
      auto a = cast(D)i;
      auto b = cast(D)j;
      bool allowed = i < j && j < 4;
      assert(a.canExportTo(b) == allowed);
      assert(b.canImportFrom(a) == allowed);
      if (allowed)
        TransferPolicy(a).requireExportTo(b);
      else
        assertThrown!PolicyViolationException(TransferPolicy(a).requireExportTo(b));
    }
  }
  TransferPackage invalid;
  invalid.sourceDomain = cast(D)255;
  invalid.targetDomain = D.secret;
  assertThrown!PolicyViolationException(TransferPolicy(D.secret).requireImportable(invalid));

  auto route = TransferRoute(D.restricted, D.secret, "a", "b", "text/plain", 5);
  auto m = ChannelManifest(TransferId.fromValue("0001-a"), D.restricted, D.secret,
      D.open, "a", "b", "text/plain", 5, 101);
  assert(route.requireInbound(D.secret, m, 5, 100) == D.secret);
  assertThrown!PolicyViolationException(route.requireInbound(D.secret, m, 5, 101));
  assertThrown!PolicyViolationException(route.requireInbound(D.secret, m, 4, 100));
  assertThrown!PolicyViolationException(route.requireInbound(D.confidential, m, 5, 100));
  void denied(ChannelManifest bad) {
    assertThrown!PolicyViolationException(route.requireInbound(D.secret, bad, bad.plaintextBytes, 100));
  }
  auto bad = m;
  bad.source = D.open;
  denied(bad);
  bad = m;
  bad.target = D.confidential;
  denied(bad);
  bad = m;
  bad.classification = D.confidential;
  denied(bad);
  bad = m;
  bad.sourceTenant = "x";
  denied(bad);
  bad = m;
  bad.targetTenant = "x";
  denied(bad);
  bad = m;
  bad.contentType = "text/html";
  denied(bad);
  bad = m;
  bad.plaintextBytes = 6;
  denied(bad);
  bad = m;
  bad.id = TransferId.init;
  denied(bad);
  foreach (id; ["../a", "a_b", "ä", "12345678901234567890123456789012345678901234567890123456789012345"]) {
    bad.id = TransferId.fromValue(id);
    denied(bad);
  }
}
