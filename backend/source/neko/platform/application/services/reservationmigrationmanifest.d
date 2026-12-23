// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.reservationmigrationmanifest;

import neko.platform.domain.entities.landscape : Landscape;
import neko.platform.application.services.reservationsnapshot :
    ReservationSnapshot, ReservationAccountPlanScope;
import neko.platform.application.services.reservationmigrationpreflight :
    MigrationPreflight, MigrationDiagnostic;
import neko.platform.application.services.reservationmigrationreconciliation :
    LegacyCandidateMapping, reconcileLegacyCandidate;
import neko.platform.application.services.reservationmigrationinventory :
    MigrationInventoryEvidence, reconcileMigrationInventory;
import neko.platform.application.services.reservationsnapshotcodec : JsonReservationSnapshotCodec;
import std.conv : to;
import std.digest : toHexString, LetterCase;
import std.digest.sha : sha256Of;

@safe:

/// All revisions are opaque tokens from independently trusted sources.
/// The mapping token identifies the exact reviewed mapping version.
struct MigrationManifestContext {
  ReservationAccountPlanScope scope_;
  string sourceAccountKey;
  string sourcePlanKey;
  string sourceRevision;
  string mappingRevision;
  string inventoryRevision;

  bool isAssigned() const {
    return scope_.isAssigned && sourceAccountKey.length && sourcePlanKey.length &&
      sourceRevision.length && mappingRevision.length && inventoryRevision.length;
  }
}

/// Internal evidence of the bytes checked by the two read-only gates.
/// A checksum is NOT a signature, approval, credential or proof of freshness.
struct ReservationMigrationManifest {
  enum schemaVersion = "neko.reservation.migration.manifest.v1";
  string schema;
  string snapshotSchema;
  MigrationManifestContext context;
  string payloadSha256;
  string manifestSha256;
}

struct PreparedReservationMigration {
  MigrationPreflight report;
  ReservationMigrationManifest manifest;
  string payload;

  bool isPrepared() const {
    return report.isCompatible && manifest.manifestSha256.length == 64 && payload.length != 0;
  }
}

private string digest(string bytes) {
  return sha256Of(bytes).toHexString!(LetterCase.lower).idup;
}

private string fingerprint(const ref ReservationMigrationManifest manifest) {
  // Byte-length framing avoids delimiter collisions and preserves leading zeros.
  string canonical;
  foreach (part; [manifest.schema, manifest.snapshotSchema,
      manifest.context.scope_.storageKey(), manifest.context.sourceAccountKey,
      manifest.context.sourcePlanKey, manifest.context.sourceRevision,
      manifest.context.mappingRevision, manifest.context.inventoryRevision,
      manifest.payloadSha256])
    canonical ~= part.length.to!string ~ ":" ~ part;
  return digest(canonical);
}

/// The caller must freeze the inputs and independently establish provenance,
/// mapping identity, revision consistency and unit-policy confirmation.
/// No writes, approvals, or provider calls. No payload on a failed gate.
PreparedReservationMigration prepareReservationMigration(
    const ref MigrationManifestContext expected, const ref Landscape landscape,
    const ref LegacyCandidateMapping mapping, ReservationSnapshot candidate,
    const ref MigrationInventoryEvidence evidence, bool reservationUnitsConfirmed) {
  PreparedReservationMigration result;
  if (!expected.isAssigned || expected.scope_ != mapping.plan.target ||
      expected.sourceAccountKey != mapping.plan.sourceAccountKey ||
      expected.sourcePlanKey != mapping.plan.sourcePlanKey) {
    result.report.blockers ~= MigrationDiagnostic("migration.manifest.context", "manifest");
    return result;
  }
  result.report = reconcileLegacyCandidate(expected.sourceAccountKey,
    landscape, mapping, candidate, reservationUnitsConfirmed);
  if (!result.report.isCompatible) return result;
  result.report = reconcileMigrationInventory(expected.scope_, expected.sourceRevision,
    expected.inventoryRevision, candidate, evidence);
  if (!result.report.isCompatible) return result;

  try {
    auto payload = (new JsonReservationSnapshotCodec()).encode(candidate);
    ReservationMigrationManifest manifest;
    manifest.schema = ReservationMigrationManifest.schemaVersion;
    manifest.snapshotSchema = JsonReservationSnapshotCodec.schemaVersion;
    manifest.context = expected;
    manifest.payloadSha256 = digest(payload);
    manifest.manifestSha256 = fingerprint(manifest);
    result.manifest = manifest;
    result.payload = payload;
  } catch (Exception) {
    result.report.blockers ~= MigrationDiagnostic("migration.manifest.encoding", "manifest");
  }
  return result;
}

/// Verify exact bytes and context against a previously retained trusted
/// fingerprint. Never accept the expected digest from the submitted manifest.
/// This performs integrity checks only, not authorization or revalidation of
/// source systems. The payload contains internal locators; do not log it.
bool matchesReservationMigrationManifest(const ref MigrationManifestContext expected,
    string expectedFingerprint, const ref ReservationMigrationManifest manifest,
    string payload) {
  if (!expected.isAssigned || expectedFingerprint.length != 64 ||
      manifest.schema != ReservationMigrationManifest.schemaVersion ||
      manifest.snapshotSchema != JsonReservationSnapshotCodec.schemaVersion ||
      manifest.context != expected || manifest.manifestSha256 != expectedFingerprint ||
      !payload.length || payload.length > JsonReservationSnapshotCodec.maxPayloadBytes)
    return false;
  if (digest(payload) != manifest.payloadSha256 ||
      fingerprint(manifest) != expectedFingerprint)
    return false;
  try {
    return (new JsonReservationSnapshotCodec()).decode(payload).scope_ == expected.scope_;
  } catch (Exception) {
    return false;
  }
}

unittest {
  import neko.platform.domain.entities.landscape :
      LegacySub = Subaccount, Tenant, LegacyPlan = ServicePlan, LegacyGrant = Entitlement;
  import neko.platform.domain.enumerations.security : SecurityDomain;
  import neko.platform.application.services.reservationmigrationpreflight : LegacyTenantMapping;
  import neko.platform.application.services.reservationmigrationreconciliation : LegacyGrantMapping;
  import uim.domains.management : TenantId, GlobalAccountId, ServicePlanId,
      GlobalAccount, ServicePlan, Subaccount, SubaccountId, Entitlement, EntitlementId;

  assert(digest("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
  Landscape legacy;
  LegacyPlan plan;
  plan.key = "support.premium";
  plan.unit = "unit-month";
  legacy.plans = [plan];
  legacy.global.entitlements = [LegacyGrant(plan.key, 10)];
  LegacySub sub;
  sub.key = "alpha";
  sub.entitlements = [LegacyGrant(plan.key, 5)];
  Tenant tenant;
  tenant.key = "default";
  sub.tenants = [tenant];
  legacy.subaccounts = [sub];

  LegacyCandidateMapping mapping;
  mapping.plan.sourceAccountKey = "legacy-account";
  mapping.plan.sourcePlanKey = plan.key;
  auto scope_ = ReservationAccountPlanScope(SecurityDomain.open,
      TenantId("t-0001"), GlobalAccountId("g-01"), ServicePlanId("p-01"));
  mapping.plan.target = scope_;
  auto subId = SubaccountId("0001");
  mapping.plan.tenants = [LegacyTenantMapping(sub.key, tenant.key, scope_.tenant, subId)];
  mapping.grants = [LegacyGrantMapping("global", EntitlementId("000root")),
      LegacyGrantMapping("subaccount:alpha", EntitlementId("000grant"))];

  ReservationSnapshot candidate;
  candidate.scope_ = scope_;
  candidate.account = GlobalAccount(scope_.tenant);
  candidate.account.id = scope_.account;
  candidate.plan = ServicePlan(scope_.tenant);
  candidate.plan.id = scope_.plan;
  candidate.plan.unit = plan.unit;
  candidate.plan.maxQuota = 10;
  auto target = Subaccount(scope_.tenant);
  target.id = subId;
  target.globalAccountId = scope_.account;
  candidate.subaccounts = [target];
  auto root = Entitlement(scope_.tenant);
  root.id = mapping.grants[0].targetId;
  root.globalAccountId = scope_.account;
  root.servicePlanId = scope_.plan;
  root.quotaAssigned = 10;
  root.quotaRemaining = 10;
  auto child = root;
  child.id = mapping.grants[1].targetId;
  child.subaccountId = subId;
  child.quotaAssigned = 5;
  child.quotaRemaining = 5;
  candidate.entitlements = [root, child];


  auto context = MigrationManifestContext(scope_, "legacy-account", plan.key,
    "source-001", "mapping-001", "inventory-001");
  auto evidence = MigrationInventoryEvidence(scope_, context.sourceRevision,
    context.inventoryRevision, true);
  auto prepared = prepareReservationMigration(context, legacy, mapping, candidate, evidence, true);
  assert(prepared.isPrepared);
  auto again = prepareReservationMigration(context, legacy, mapping, candidate, evidence, true);
  assert(again.isPrepared && again.manifest.manifestSha256 == prepared.manifest.manifestSha256);
  auto retained = prepared.manifest.manifestSha256;
  assert(matchesReservationMigrationManifest(context, retained, prepared.manifest, prepared.payload));
  assert(!matchesReservationMigrationManifest(context, retained, prepared.manifest, prepared.payload ~ " "));
  assert(!matchesReservationMigrationManifest(context, "", prepared.manifest, prepared.payload));
  // D ref parameters require addressable values, including negative test fixtures.
  ReservationMigrationManifest emptyManifest;
  assert(!matchesReservationMigrationManifest(context, retained, emptyManifest, prepared.payload));

  auto changedContext = context;
  changedContext.mappingRevision = "mapping-002";
  auto changed = prepareReservationMigration(changedContext, legacy, mapping, candidate, evidence, true);
  assert(changed.isPrepared && changed.manifest.manifestSha256 != retained);
  assert(!matchesReservationMigrationManifest(context, retained, changed.manifest, changed.payload));
  auto tampered = prepared.manifest;
  tampered.context = changedContext;
  assert(!matchesReservationMigrationManifest(changedContext, retained, tampered, prepared.payload));

  auto other = candidate;
  other.account.displayName = "changed";
  auto modified = prepareReservationMigration(context, legacy, mapping, other, evidence, true);
  assert(modified.isPrepared && modified.manifest.payloadSha256 != prepared.manifest.payloadSha256);
  assert(!matchesReservationMigrationManifest(context, retained, prepared.manifest, modified.payload));

  changedContext = context;
  changedContext.inventoryRevision = "inventory-002";
  auto failed = prepareReservationMigration(changedContext, legacy, mapping, candidate, evidence, true);
  assert(!failed.isPrepared && !failed.report.isCompatible && !failed.payload.length);
  failed = prepareReservationMigration(context, legacy, mapping, candidate, evidence, false);
  assert(!failed.isPrepared && !failed.payload.length);
  evidence.complete = false;
  failed = prepareReservationMigration(context, legacy, mapping, candidate, evidence, true);
  assert(!failed.isPrepared && !failed.payload.length);
  assert(!PreparedReservationMigration.init.isPrepared);
}
