// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.reservationmigrationreconciliation;

import neko.platform.domain.entities.landscape : Landscape, LegacyGrant = Entitlement;
import neko.platform.application.services.reservationmigrationpreflight :
    LegacyPlanMapping, MigrationDiagnostic, MigrationPreflight, inspectLegacyReservationPlan;
import neko.platform.application.services.reservationsnapshot :
    ReservationSnapshot, validateReservationSnapshot;
import neko.platform.application.services.domainsprovisioning : applyLegacyQuotaAmount;
import uim.domains.management : AccountDirectory, SubaccountId, EntitlementId, DomainGrant = Entitlement;

@safe:

alias MigrationDirectoryId = typeof(AccountDirectory.init.id);

struct LegacyDirectoryMapping {
  string key;
  MigrationDirectoryId targetId;
}

/// node is "global", "directory:<legacy key>" or "subaccount:<legacy key>".
struct LegacyGrantMapping {
  string node;
  EntitlementId targetId;
}

struct LegacyCandidateMapping {
  LegacyPlanMapping plan;
  LegacyDirectoryMapping[] directories;
  LegacyGrantMapping[] grants;
}

/// Compare an independently assembled snapshot to the complete source plan.
/// The caller must independently verify identity mappings, inventory evidence,
/// scope authorization, and the explicit confirmation of unit equivalence.
/// Success establishes structural/quantity agreement only; never writes state.
MigrationPreflight reconcileLegacyCandidate(string sourceAccountKey,
    const ref Landscape landscape, const ref LegacyCandidateMapping mapping,
    const ref ReservationSnapshot candidate, bool reservationUnitsConfirmed) {
  auto report = inspectLegacyReservationPlan(sourceAccountKey, landscape, mapping.plan);
  if (!report.isCompatible) return report;

  void issue(string code, string node) {
    report.blockers ~= MigrationDiagnostic(code, node);
  }

  if (!reservationUnitsConfirmed)
    issue("migration.candidate.unitConfirmation", "global");
  foreach (ref plan; landscape.plans)
    if (plan.key == mapping.plan.sourcePlanKey && plan.unit != candidate.plan.unit)
      issue("migration.candidate.unitMismatch", "global");

  if (!validateReservationSnapshot(mapping.plan.target, candidate).isValid) {
    issue("migration.candidate.snapshot", "global");
    return report;
  }

  MigrationDirectoryId directoryId(string key, string node) {
    MigrationDirectoryId result;
    if (!key.length) return result;
    size_t matches;
    foreach (ref m; mapping.directories)
      if (m.key == key) {
        ++matches;
        result = m.targetId;
      }
    if (matches != 1 || !result.isAssigned)
      issue("migration.candidate.directoryMapping", node);
    return result;
  }

  bool[string] directoryIds;
  bool[string] subaccountIds;
  bool[string] grantIds;
  size_t grantCount;
  size_t directoryCount;
  size_t subaccountCount;

  // Return whether the legacy node participates. The first gate already
  // rejected duplicates, invalid amounts and missing immediate parents.
  bool matchGrant(string node, MigrationDirectoryId dirId, SubaccountId subId,
      const(LegacyGrant)[] entries) {
    foreach (ref entry; entries) {
      if (entry.plan != mapping.plan.sourcePlanKey) continue;
      ++grantCount;
      EntitlementId grantId;
      size_t mappings;
      foreach (ref m; mapping.grants)
        if (m.node == node) {
          ++mappings;
          grantId = m.targetId;
        }
      if (mappings != 1 || !grantId.isAssigned) {
        issue("migration.candidate.grantMapping", node);
        return true;
      }
      if ((grantId.value in grantIds) !is null)
        issue("migration.candidate.grantCollision", node);
      grantIds[grantId.value] = true;
      DomainGrant expected;
      if (!applyLegacyQuotaAmount(entry.quota, expected).isValid) {
        issue("migration.candidate.quotaAmount", node);
        return true;
      }
      size_t matches;
      foreach (ref actual; candidate.entitlements) {
        if (actual.id != grantId) continue;
        ++matches;
        if (actual.directoryId != dirId || actual.subaccountId != subId ||
            actual.quotaAssigned != expected.quotaAssigned ||
            actual.unlimited != expected.unlimited)
          issue("migration.candidate.grantMismatch", node);
      }
      if (matches != 1) issue("migration.candidate.grantMissing", node);
      return true;
    }
    return false;
  }

  bool participates(const(LegacyGrant)[] entries) {
    foreach (ref entry; entries)
      if (entry.plan == mapping.plan.sourcePlanKey) return true;
    return false;
  }

  matchGrant("global", MigrationDirectoryId.init, SubaccountId.init, landscape.global.entitlements);
  foreach (ref d; landscape.directories) {
    if (!participates(d.entitlements)) continue;
    ++directoryCount;
    auto node = "directory:" ~ d.key;
    auto id = directoryId(d.key, node);
    auto parent = directoryId(d.parent, node);
    if (id.isAssigned) {
      if ((id.value in directoryIds) !is null)
        issue("migration.candidate.directoryCollision", node);
      directoryIds[id.value] = true;
    }
    size_t matches;
    foreach (ref actual; candidate.directories) {
      if (actual.id != id) continue;
      ++matches;
      if (actual.parentDirectoryId != parent || actual.manageEntitlements != d.manageEntitlements)
        issue("migration.candidate.directoryMismatch", node);
    }
    if (matches != 1) issue("migration.candidate.directoryMissing", node);
    matchGrant(node, id, SubaccountId.init, d.entitlements);
  }

  foreach (ref s; landscape.subaccounts) {
    if (!participates(s.entitlements)) continue;
    ++subaccountCount;
    auto node = "subaccount:" ~ s.key;
    SubaccountId id;
    // The preflight established exactly one mapping for this pair.
    foreach (ref m; mapping.plan.tenants)
      if (m.subaccountKey == s.key && m.tenantKey == s.tenants[0].key)
        id = m.targetSubaccount;
    if (id.isAssigned) {
      if ((id.value in subaccountIds) !is null)
        issue("migration.candidate.subaccountCollision", node);
      subaccountIds[id.value] = true;
    }
    auto parent = directoryId(s.directory, node);
    size_t matches;
    foreach (ref actual; candidate.subaccounts)
      if (actual.id == id) {
        ++matches;
        if (actual.parentDirectoryId != parent)
          issue("migration.candidate.subaccountMismatch", node);
      }
    if (matches != 1) issue("migration.candidate.subaccountMissing", node);
    matchGrant(node, MigrationDirectoryId.init, id, s.entitlements);
  }

  // This pilot accepts exactly the participating hierarchy. Extra nodes or
  // extra mappings are not silently incorporated into the account/plan.
  if (grantCount != candidate.entitlements.length || grantCount != mapping.grants.length)
    issue("migration.candidate.grantCount", "global");
  if (directoryCount != candidate.directories.length || directoryCount != mapping.directories.length)
    issue("migration.candidate.directoryCount", "global");
  if (subaccountCount != candidate.subaccounts.length)
    issue("migration.candidate.subaccountCount", "global");
  return report;
}

unittest {
  import neko.platform.domain.entities.landscape : LegacySub = Subaccount, Tenant, LegacyPlan = ServicePlan, Directory;
  import neko.platform.domain.enumerations.security : SecurityDomain;
  import neko.platform.application.services.reservationmigrationpreflight : LegacyTenantMapping;
  import neko.platform.application.services.reservationsnapshot : ReservationAccountPlanScope;
  import uim.domains.management : TenantId, GlobalAccountId, ServicePlanId, GlobalAccount, ServicePlan, Subaccount;

  bool has(MigrationPreflight result, string code) {
    foreach (ref blocker; result.blockers)
      if (blocker.code == code) return true;
    return false;
  }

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
  auto root = DomainGrant(scope_.tenant);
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

  assert(reconcileLegacyCandidate("legacy-account", legacy, mapping, candidate, true).isCompatible);
  assert(has(reconcileLegacyCandidate("legacy-account", legacy, mapping, candidate, false),
      "migration.candidate.unitConfirmation"));
  candidate.entitlements[1].quotaAssigned = 4;
  candidate.entitlements[1].quotaRemaining = 4;
  assert(has(reconcileLegacyCandidate("legacy-account", legacy, mapping, candidate, true),
      "migration.candidate.grantMismatch"));
  candidate.entitlements[1] = child;
  mapping.grants[1].targetId = mapping.grants[0].targetId;
  assert(has(reconcileLegacyCandidate("legacy-account", legacy, mapping, candidate, true),
      "migration.candidate.grantCollision"));
  mapping.grants[1].targetId = child.id;
  candidate.plan.unit = "other-unit";
  assert(has(reconcileLegacyCandidate("legacy-account", legacy, mapping, candidate, true),
      "migration.candidate.unitMismatch"));
  candidate.plan.unit = plan.unit;
  assert(reconcileLegacyCandidate("legacy-account", legacy, mapping, candidate, true).isCompatible);

  Directory dir;
  dir.key = "directory-01";
  dir.manageEntitlements = true;
  dir.entitlements = [LegacyGrant(plan.key, 5)];
  legacy.directories = [dir];
  legacy.subaccounts[0].directory = dir.key;
  auto dirId = MigrationDirectoryId("000dir");
  mapping.directories = [LegacyDirectoryMapping(dir.key, dirId)];
  mapping.grants ~= LegacyGrantMapping("directory:" ~ dir.key, EntitlementId("000directorygrant"));
  auto targetDir = AccountDirectory(scope_.tenant);
  targetDir.id = dirId;
  targetDir.globalAccountId = scope_.account;
  targetDir.manageEntitlements = true;
  candidate.directories = [targetDir];
  candidate.subaccounts[0].parentDirectoryId = dirId;
  auto directoryGrant = root;
  directoryGrant.id = mapping.grants[2].targetId;
  directoryGrant.directoryId = dirId;
  directoryGrant.quotaAssigned = 5;
  directoryGrant.quotaRemaining = 5;
  candidate.entitlements ~= directoryGrant;
  assert(reconcileLegacyCandidate("legacy-account", legacy, mapping, candidate, true).isCompatible);
  mapping.directories ~= LegacyDirectoryMapping("unused", MigrationDirectoryId("extra"));
  assert(has(reconcileLegacyCandidate("legacy-account", legacy, mapping, candidate, true),
      "migration.candidate.directoryCount"));
}
