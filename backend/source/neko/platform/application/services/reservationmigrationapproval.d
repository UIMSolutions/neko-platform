// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.reservationmigrationapproval;

import neko.platform.application.services.reservationmigrationmanifest :
    MigrationManifestContext, ReservationMigrationManifest, matchesReservationMigrationManifest;
import neko.platform.application.services.reservationmigrationpreflight :
    MigrationDiagnostic, MigrationPreflight;

@safe:

enum MigrationApprovalState : ubyte {
  unknown,
  approved,
  revoked,
  consumed
}

/// A persisted approval produced outside this gate by an authenticated,
/// authorized workflow. It binds a single executor and manifest. Neither
/// this type nor its public fields establish authority.
struct ReservationMigrationApproval {
  string approvalId;
  string recordRevision;
  MigrationApprovalState state;
  MigrationManifestContext context;
  string manifestFingerprint;
  string policyRevision;
  string approverPrincipal;
  string executorPrincipal;
  long issuedAtUnixSeconds;
  long expiresAtUnixSeconds;
}

/// Current independently resolved observations. All fields are outputs of
/// trusted adapters, NEVER client request data. Principal keys must be
/// canonical identities (not aliases or mutable display names). Both
/// decisions must be evaluated for this exact scope and respective
/// approve/execute permissions under the current policy revision.
struct MigrationApprovalObservation {
  MigrationManifestContext context;
  string approvalId;
  string latestApprovalRevision;
  string policyRevision;
  string approverPrincipal;
  string authenticatedExecutor;
  bool approverAuthorized;
  bool executorAuthorized;
  long nowUnixSeconds;
  long maximumLifetimeSeconds;
}

/// Read-only eligibility check: success means matching approval, current
/// observations and manifest bytes, NOT a cutover authorization token.
/// Adapters must retrieve latest trusted evidence and bind it to an
/// execution fence, then atomically consume approval with the target CAS.
/// This method neither consumes an approval nor performs any write.
MigrationPreflight inspectReservationMigrationApproval(
    const ref MigrationApprovalObservation live,
    const ref ReservationMigrationApproval approval,
    const ref ReservationMigrationManifest manifest, string payload) {
  MigrationPreflight report;
  void issue(string code) {
    // Omit all principal keys, resource IDs, fingerprints and locators.
    report.blockers ~= MigrationDiagnostic(code, "approval");
  }

  if (!live.context.isAssigned || live.context != approval.context ||
      !live.approvalId.length || live.approvalId != approval.approvalId ||
      !live.latestApprovalRevision.length || live.latestApprovalRevision != approval.recordRevision ||
      approval.state != MigrationApprovalState.approved)
    issue("migration.approval.record");

  if (!live.policyRevision.length || live.policyRevision != approval.policyRevision ||
      !live.approverAuthorized || !live.executorAuthorized ||
      !live.approverPrincipal.length || !live.authenticatedExecutor.length ||
      live.approverPrincipal != approval.approverPrincipal ||
      live.authenticatedExecutor != approval.executorPrincipal ||
      live.approverPrincipal == live.authenticatedExecutor)
    issue("migration.approval.authority");

  // Positive seconds since Unix epoch; expiration is exclusive. With
  // positive ordered endpoints their difference cannot overflow a long.
  if (live.nowUnixSeconds <= 0 || live.maximumLifetimeSeconds <= 0 ||
      approval.issuedAtUnixSeconds <= 0 ||
      approval.expiresAtUnixSeconds <= approval.issuedAtUnixSeconds ||
      approval.issuedAtUnixSeconds > live.nowUnixSeconds ||
      approval.expiresAtUnixSeconds <= live.nowUnixSeconds ||
      (approval.expiresAtUnixSeconds > approval.issuedAtUnixSeconds &&
       approval.issuedAtUnixSeconds > 0 &&
       approval.expiresAtUnixSeconds - approval.issuedAtUnixSeconds > live.maximumLifetimeSeconds))
    issue("migration.approval.time");

  // Avoid decoding untrusted payloads when policy or record checks fail.
  if (report.isCompatible && !matchesReservationMigrationManifest(live.context,
      approval.manifestFingerprint, manifest, payload))
    issue("migration.approval.manifest");
  return report;
}

unittest {
  import neko.platform.domain.entities.landscape :
      Landscape, LegacySub = Subaccount, Tenant, LegacyPlan = ServicePlan, LegacyGrant = Entitlement;
  import neko.platform.domain.enumerations.security : SecurityDomain;
  import neko.platform.application.services.reservationsnapshot : ReservationSnapshot, ReservationAccountPlanScope;
  import neko.platform.application.services.reservationmigrationpreflight : LegacyTenantMapping;
  import neko.platform.application.services.reservationmigrationreconciliation : LegacyCandidateMapping, LegacyGrantMapping;
  import neko.platform.application.services.reservationmigrationinventory : MigrationInventoryEvidence;
  import neko.platform.application.services.reservationmigrationmanifest : prepareReservationMigration;
  import uim.domains.management : TenantId, GlobalAccountId, ServicePlanId,
      GlobalAccount, ServicePlan, Subaccount, SubaccountId, Entitlement, EntitlementId;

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

  ReservationMigrationApproval approval;
  approval.approvalId = "approval-01";
  approval.recordRevision = "approval-rev1";
  approval.state = MigrationApprovalState.approved;
  approval.context = context;
  approval.manifestFingerprint = prepared.manifest.manifestSha256;
  approval.policyRevision = "policy-01";
  approval.approverPrincipal = "principal-reviewer";
  approval.executorPrincipal = "principal-operator";
  approval.issuedAtUnixSeconds = 100;
  approval.expiresAtUnixSeconds = 200;

  MigrationApprovalObservation live;
  live.context = context;
  live.approvalId = approval.approvalId;
  live.latestApprovalRevision = approval.recordRevision;
  live.policyRevision = approval.policyRevision;
  live.approverPrincipal = approval.approverPrincipal;
  live.authenticatedExecutor = approval.executorPrincipal;
  live.approverAuthorized = true;
  live.executorAuthorized = true;
  live.nowUnixSeconds = 150;
  live.maximumLifetimeSeconds = 100;

  bool eligible() {
    return inspectReservationMigrationApproval(live, approval, prepared.manifest, prepared.payload).isCompatible;
  }

  assert(eligible());
  auto trusted = live;
  auto retained = approval;
  live.executorAuthorized = false;
  assert(!eligible());
  live = trusted;
  live.approverAuthorized = false;
  assert(!eligible());
  live = trusted;
  live.authenticatedExecutor = live.approverPrincipal;
  approval.executorPrincipal = approval.approverPrincipal;
  assert(!eligible());
  approval = retained;
  live = trusted;
  live.context.sourceRevision = "source-002";
  assert(!eligible());
  live = trusted;
  live.context.scope_.tenant = TenantId("t-foreign");
  assert(!eligible());
  live = trusted;
  live.policyRevision = "policy-02";
  assert(!eligible());
  live = trusted;
  live.latestApprovalRevision = "approval-rev2";
  assert(!eligible());
  live = trusted;
  approval.state = MigrationApprovalState.revoked;
  assert(!eligible());
  approval.state = MigrationApprovalState.consumed;
  assert(!eligible());
  approval = retained;
  live.nowUnixSeconds = 200;
  assert(!eligible());
  live.nowUnixSeconds = 99;
  assert(!eligible());
  live = trusted;
  live.maximumLifetimeSeconds = 99;
  assert(!eligible());
  live = trusted;
  approval.expiresAtUnixSeconds = long.max;
  assert(!eligible());
  approval = retained;
  approval.manifestFingerprint = "untrusted";
  assert(!eligible());
  approval = retained;
  assert(!inspectReservationMigrationApproval(live, approval, prepared.manifest,
      prepared.payload ~ " ").isCompatible);
  ReservationMigrationApproval absent;
  assert(!inspectReservationMigrationApproval(live, absent, prepared.manifest, prepared.payload).isCompatible);
  assert(eligible());
}
