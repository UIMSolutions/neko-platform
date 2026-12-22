// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.reservationmigrationpreflight;

import neko.platform.domain.entities.landscape : Landscape, Entitlement, Meter, unlimited, maxDirectoryDepth;
import neko.platform.application.services.reservationsnapshot : ReservationAccountPlanScope;
import neko.platform.application.services.domainsprovisioning : applyLegacyQuotaAmount;
import uim.domains.management : TenantId, SubaccountId, DomainGrant = Entitlement;

@safe:

/// Explicit mapping from a local tenant, qualified by its subaccount.
/// The caller must obtain these mappings from an authoritative source.
struct LegacyTenantMapping {
  string subaccountKey;
  string tenantKey;
  TenantId targetTenant;
  SubaccountId targetSubaccount;
}

struct LegacyPlanMapping {
  string sourceAccountKey;
  string sourcePlanKey;
  ReservationAccountPlanScope target;
  LegacyTenantMapping[] tenants;
}

struct MigrationDiagnostic {
  string code;
  string node;
}

struct MigrationPreflight {
  MigrationDiagnostic[] blockers;
  bool isCompatible() const { return blockers.length == 0; }
}

/// Read-only first gate for a single legacy account/plan. This intentionally
/// rejects cases requiring quota partitioning or entitlement reshaping. It
/// does not create IDs, build a reservation snapshot, authorize an actor,
/// reconcile provider inventory, or migrate any state. Only call with a
/// complete landscape for the trusted account and an internal mapping.
MigrationPreflight inspectLegacyReservationPlan(string sourceAccountKey,
    const ref Landscape landscape, const ref LegacyPlanMapping mapping) {
  MigrationPreflight report;
  void issue(string code, string node) {
    report.blockers ~= MigrationDiagnostic(code, node);
  }

  if (sourceAccountKey.length == 0 || sourceAccountKey != mapping.sourceAccountKey ||
      mapping.sourcePlanKey.length == 0 || !mapping.target.isAssigned) {
    issue("migration.scope", "global");
    return report;
  }

  auto planKey = mapping.sourcePlanKey;
  size_t planCount;
  foreach (ref plan; landscape.plans) {
    if (plan.key != planKey) continue;
    ++planCount;
    // Billing-unit quantities cannot be interpreted as instance quotas.
    if (plan.meter != Meter.none || plan.unit.length == 0)
      issue("migration.plan.unitPolicy", "global");
  }
  if (planCount != 1) issue("migration.plan.identity", "global");

  size_t[string] directories;
  size_t[string] subaccounts;
  foreach (i, ref d; landscape.directories) {
    auto node = "directory:" ~ d.key;
    if (d.key.length == 0 || (d.key in directories) !is null)
      issue("migration.directory.identity", node);
    else directories[d.key] = i + 1;
  }
  foreach (i, ref s; landscape.subaccounts) {
    auto node = "subaccount:" ~ s.key;
    if (s.key.length == 0 || (s.key in subaccounts) !is null)
      issue("migration.subaccount.identity", node);
    else subaccounts[s.key] = i + 1;
  }

  struct Grant {
    string node;
    string parent;
    long quota;
  }
  Grant[] grants;
  long[string] quotas;

  bool collect(string node, string parent, const(Entitlement)[] entries) {
    bool found;
    foreach (ref e; entries) {
      if (e.plan != planKey) continue;
      if (found || (node in quotas) !is null) {
        issue("migration.quota.duplicate", node);
        continue;
      }
      found = true;
      DomainGrant candidate;
      if (!applyLegacyQuotaAmount(e.quota, candidate).isValid) {
        issue("migration.quota.amount", node);
        continue;
      }
      quotas[node] = e.quota;
      grants ~= Grant(node, parent, e.quota);
    }
    return found;
  }

  string parentNode(string directory) {
    return directory.length ? "directory:" ~ directory : "global";
  }

  void checkPath(string node, string directory) {
    bool[string] seen;
    size_t levels;
    while (directory.length) {
      auto entry = directory in directories;
      if (entry is null) {
        issue("migration.hierarchy.missing", node);
        return;
      }
      if ((directory in seen) !is null) {
        issue("migration.hierarchy.cycle", node);
        return;
      }
      if (++levels > maxDirectoryDepth) {
        issue("migration.hierarchy.depth", node);
        return;
      }
      seen[directory] = true;
      const ref d = landscape.directories[*entry - 1];
      if (!d.manageEntitlements)
        issue("migration.hierarchy.delegationPolicy", node);
      directory = d.parent;
    }
  }

  if (!collect("global", "", landscape.global.entitlements))
    issue("migration.quota.root", "global");
  foreach (ref d; landscape.directories) {
    auto node = "directory:" ~ d.key;
    if (!collect(node, parentNode(d.parent), d.entitlements)) continue;
    if (!d.manageEntitlements)
      issue("migration.hierarchy.ignoredGrant", node);
    checkPath(node, d.parent);
  }

  bool[string] mappedTargets;
  bool[] usedMappings = new bool[mapping.tenants.length];
  size_t participating;
  foreach (ref s; landscape.subaccounts) {
    auto node = "subaccount:" ~ s.key;
    if (!collect(node, parentNode(s.directory), s.entitlements)) continue;
    ++participating;
    checkPath(node, s.directory);
    if (s.domain != mapping.target.domain)
      issue("migration.scope.domainPartition", node);
    // The legacy grant is at subaccount level. Multiple local tenants need
    // an explicit partition policy; mapping all to the same tenant is unsafe.
    if (s.tenants.length != 1 || s.tenants[0].key.length == 0) {
      issue("migration.scope.tenantPartition", node);
      continue;
    }
    size_t matches;
    foreach (i, ref m; mapping.tenants) {
      if (m.subaccountKey != s.key || m.tenantKey != s.tenants[0].key) continue;
      ++matches;
      usedMappings[i] = true;
      if (m.targetTenant != mapping.target.tenant || !m.targetSubaccount.isAssigned) {
        issue("migration.scope.tenantMapping", node);
        continue;
      }
      auto key = m.targetSubaccount.value;
      if ((key in mappedTargets) !is null)
        issue("migration.scope.targetCollision", node);
      mappedTargets[key] = true;
    }
    if (matches != 1) issue("migration.scope.mappingCount", node);
  }
  if (participating == 0) issue("migration.scope.noConsumers", "global");
  foreach (used; usedMappings)
    if (!used) issue("migration.scope.unusedMapping", "global");

  // Immediate parent grants are mandatory. Never flatten a legacy directory
  // or replicate shared capacity into independent account/tenant snapshots.
  // Bounded sums avoid overflow even if the source contains many grants.
  long[string] assigned;
  foreach (ref grant; grants) {
    if (!grant.parent.length) continue;
    auto parent = grant.parent in quotas;
    if (parent is null) {
      issue("migration.quota.parent", grant.node);
      continue;
    }
    if (*parent == unlimited) continue;
    auto used = assigned.get(grant.parent, 0L);
    if (grant.quota == unlimited || grant.quota > *parent - used) {
      issue("migration.quota.exceedsParent", grant.node);
      continue;
    }
    assigned[grant.parent] = used + grant.quota;
  }
  return report;
}

unittest {
  import neko.platform.domain.entities.landscape : Directory, Subaccount, Tenant, ServicePlan;
  import neko.platform.domain.enumerations.security : SecurityDomain;
  import uim.domains.management : GlobalAccountId, ServicePlanId;

  bool has(MigrationPreflight report, string code) {
    foreach (ref blocker; report.blockers)
      if (blocker.code == code) return true;
    return false;
  }

  Landscape legacy;
  ServicePlan plan;
  plan.key = "support.premium";
  plan.unit = "unit-month";
  legacy.plans = [plan];
  legacy.global.entitlements = [Entitlement(plan.key, 10)];
  Subaccount a;
  a.key = "alpha";
  a.entitlements = [Entitlement(plan.key, 5)];
  Tenant tenant;
  tenant.key = "default";
  a.tenants = [tenant];
  Subaccount b = a.copy;
  b.key = "beta";
  legacy.subaccounts = [a, b];

  LegacyPlanMapping mapping;
  mapping.sourceAccountKey = "account-legacy";
  mapping.sourcePlanKey = plan.key;
  mapping.target = ReservationAccountPlanScope(SecurityDomain.open,
      TenantId("tenant-0001"), GlobalAccountId("account-01"), ServicePlanId("plan-01"));
  mapping.tenants = [
      LegacyTenantMapping(a.key, tenant.key, mapping.target.tenant, SubaccountId("0001")),
      LegacyTenantMapping(b.key, tenant.key, mapping.target.tenant, SubaccountId("0002"))];
  auto check() { return inspectLegacyReservationPlan("account-legacy", legacy, mapping); }
  assert(check().isCompatible);
  assert(legacy.subaccounts[0].entitlements[0].quota == 5);
  assert(!inspectLegacyReservationPlan("foreign-account", legacy, mapping).isCompatible);
  mapping.tenants[1].targetSubaccount = mapping.tenants[0].targetSubaccount;
  assert(has(check(), "migration.scope.targetCollision"));
  mapping.tenants[1].targetSubaccount = SubaccountId("0002");
  mapping.tenants[1].targetTenant = TenantId("foreign");
  assert(has(check(), "migration.scope.tenantMapping"));
  mapping.tenants[1].targetTenant = mapping.target.tenant;
  legacy.subaccounts[1].domain = SecurityDomain.secret;
  assert(has(check(), "migration.scope.domainPartition"));
  legacy.subaccounts[1].domain = SecurityDomain.open;
  legacy.subaccounts[1].tenants ~= tenant;
  assert(has(check(), "migration.scope.tenantPartition"));
  legacy.subaccounts[1].tenants = [tenant];
  legacy.subaccounts[1].entitlements[0].quota = 6;
  assert(has(check(), "migration.quota.exceedsParent"));
  legacy.subaccounts[1].entitlements[0].quota = cast(long) int.max + 1;
  assert(has(check(), "migration.quota.amount"));
  legacy.subaccounts[1].entitlements[0].quota = unlimited;
  assert(has(check(), "migration.quota.exceedsParent"));
  legacy.subaccounts[1].entitlements[0].quota = 5;

  Directory d;
  d.key = "shared";
  legacy.directories = [d];
  legacy.subaccounts[1].directory = d.key;
  assert(has(check(), "migration.hierarchy.delegationPolicy"));
  assert(has(check(), "migration.quota.parent"));
  legacy.directories[0].manageEntitlements = true;
  legacy.directories[0].entitlements = [Entitlement(plan.key, 5)];
  assert(check().isCompatible);
  legacy.directories[0].parent = d.key;
  assert(has(check(), "migration.hierarchy.cycle"));
  legacy.directories[0].parent = "";
  legacy.plans[0].meter = Meter.requests;
  assert(has(check(), "migration.plan.unitPolicy"));
  legacy.plans[0].meter = Meter.none;
  assert(check().isCompatible);
}
