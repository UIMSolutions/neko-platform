// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.reservationmigrationinventory;

import neko.platform.application.services.reservationsnapshot :
    ReservationSnapshot, ReservationAccountPlanScope, validateReservationSnapshot;
import neko.platform.application.services.reservationmigrationpreflight :
    MigrationPreflight, MigrationDiagnostic;
import uim.domains.management : TenantId, GlobalAccountId, ServicePlanId,
    SubaccountId, ServiceInstanceId, ServiceBindingId, ApplicationId,
    ServiceInstance, PlatformServiceBinding;

@safe:

/// Read-only evidence projections, not new lifecycle entities. Include
/// unfinished operations and tombstones as well as running resources. An
/// authoritative inventory collector must reconcile control-plane and
/// provider observations before supplying these records.
struct MigrationInstanceObservation {
  TenantId tenant;
  GlobalAccountId account;
  ServicePlanId plan;
  SubaccountId subaccount;
  ServiceInstanceId id;
  typeof(ServiceInstance.init.environmentId) environment;
  typeof(ServiceInstance.init.status) status;
  typeof(ServiceInstance.init.quotaUnits) quotaUnits;
  string providerReference;
}

struct MigrationBindingObservation {
  TenantId tenant;
  GlobalAccountId account;
  SubaccountId subaccount;
  ServiceBindingId id;
  ServiceInstanceId instance;
  ApplicationId application;
  typeof(PlatformServiceBinding.init.status) status;
  string providerReference;
}

/// Internal trusted-port result, not a public request DTO or signature.
/// The two revision strings are opaque, supplied by the source systems.
/// Never populate evidence by projecting the candidate being validated.
struct MigrationInventoryEvidence {
  ReservationAccountPlanScope scope_;
  string sourceRevision;
  string inventoryRevision;
  bool complete;
  MigrationInstanceObservation[] instances;
  MigrationBindingObservation[] bindings;
}

/// Compare the candidate against independently collected evidence for the
/// exact source and inventory revisions. Verify provenance and freshness
/// outside this function. Completeness is an external assertion, not
/// something a local array or boolean can establish. No provider or store
/// calls and no data mutation.
MigrationPreflight reconcileMigrationInventory(const ReservationAccountPlanScope trusted,
    string expectedSourceRevision, string expectedInventoryRevision,
    const ref ReservationSnapshot candidate, const ref MigrationInventoryEvidence evidence) {
  MigrationPreflight report;
  void issue(string code, string node) {
    // Deliberately omit provider references, IDs and credential locators.
    report.blockers ~= MigrationDiagnostic(code, node);
  }

  if (!trusted.isAssigned || trusted != evidence.scope_ || trusted != candidate.scope_ ||
      !expectedSourceRevision.length || !expectedInventoryRevision.length ||
      evidence.sourceRevision != expectedSourceRevision ||
      evidence.inventoryRevision != expectedInventoryRevision || !evidence.complete) {
    issue("migration.inventory.scopeOrRevision", "inventory");
    return report;
  }
  if (!validateReservationSnapshot(trusted, candidate).isValid) {
    issue("migration.inventory.candidate", "inventory");
    return report;
  }

  size_t[string] instanceIndex;
  foreach (i, ref observed; evidence.instances) {
    if (!observed.id.isAssigned || !observed.subaccount.isAssigned ||
        observed.tenant != trusted.tenant || observed.account != trusted.account ||
        observed.plan != trusted.plan) {
      issue("migration.inventory.instanceScope", "instances");
      continue;
    }
    if ((observed.id.value in instanceIndex) !is null) {
      issue("migration.inventory.instanceDuplicate", "instances");
      continue;
    }
    instanceIndex[observed.id.value] = i + 1;
  }
  foreach (ref actual; candidate.instances) {
    auto entry = actual.id.value in instanceIndex;
    if (entry is null) {
      issue("migration.inventory.instanceMissing", "instances");
      continue;
    }
    auto observed = evidence.instances[*entry - 1];
    if (observed.subaccount != actual.subaccountId ||
        observed.environment != actual.environmentId ||
        observed.status != actual.status || observed.quotaUnits != actual.quotaUnits ||
        observed.providerReference != actual.providerResourceReference)
      issue("migration.inventory.instanceMismatch", "instances");
    instanceIndex.remove(actual.id.value);
  }
  if (instanceIndex.length)
    issue("migration.inventory.instanceSurplus", "instances");

  size_t[string] bindingIndex;
  foreach (i, ref observed; evidence.bindings) {
    if (!observed.id.isAssigned || !observed.subaccount.isAssigned ||
        !observed.instance.isAssigned || !observed.application.isAssigned ||
        observed.tenant != trusted.tenant || observed.account != trusted.account) {
      issue("migration.inventory.bindingScope", "bindings");
      continue;
    }
    if ((observed.id.value in bindingIndex) !is null) {
      issue("migration.inventory.bindingDuplicate", "bindings");
      continue;
    }
    bindingIndex[observed.id.value] = i + 1;
  }
  foreach (ref actual; candidate.bindings) {
    auto entry = actual.id.value in bindingIndex;
    if (entry is null) {
      issue("migration.inventory.bindingMissing", "bindings");
      continue;
    }
    auto observed = evidence.bindings[*entry - 1];
    if (observed.subaccount != actual.subaccountId ||
        observed.instance != actual.serviceInstanceId ||
        observed.application != actual.applicationId ||
        observed.status != actual.status ||
        observed.providerReference != actual.providerBindingReference)
      issue("migration.inventory.bindingMismatch", "bindings");
    bindingIndex.remove(actual.id.value);
  }
  if (bindingIndex.length)
    issue("migration.inventory.bindingSurplus", "bindings");

  // Credential lookup/ownership and authentication are separate gates.
  // Empty inventory is accepted only with the same scope/revision/completeness
  // requirements as a non-empty inventory.
  return report;
}

unittest {
  import neko.platform.domain.enumerations.security : SecurityDomain;
  import uim.domains.management : GlobalAccount, ServicePlan, Subaccount,
      Entitlement, EntitlementId, UserId, BindingConsumerScope;

  bool has(MigrationPreflight result, string code) {
    foreach (ref blocker; result.blockers)
      if (blocker.code == code) return true;
    return false;
  }
  auto scope_ = ReservationAccountPlanScope(SecurityDomain.open,
      TenantId("t-0001"), GlobalAccountId("g-01"), ServicePlanId("p-01"));
  auto subId = SubaccountId("sub-01");
  auto instanceId = ServiceInstanceId("000123");
  auto bindingId = ServiceBindingId("000456");
  auto appId = ApplicationId("app-01");
  ReservationSnapshot candidate;
  candidate.scope_ = scope_;
  candidate.account = GlobalAccount(scope_.tenant);
  candidate.account.id = scope_.account;
  candidate.plan = ServicePlan(scope_.tenant);
  candidate.plan.id = scope_.plan;
  candidate.plan.maxQuota = 10;
  auto sub = Subaccount(scope_.tenant);
  sub.id = subId;
  sub.globalAccountId = scope_.account;
  candidate.subaccounts = [sub];

  auto root = Entitlement(scope_.tenant);
  root.id = EntitlementId("root");
  root.globalAccountId = scope_.account;
  root.servicePlanId = scope_.plan;
  root.quotaAssigned = 10;
  root.quotaRemaining = 10;
  auto grant = root;
  grant.id = EntitlementId("grant");
  grant.subaccountId = subId;
  grant.quotaAssigned = 5;
  grant.quotaUsed = 2;
  grant.quotaRemaining = 3;
  candidate.entitlements = [root, grant];

  auto actor = UserId("fixture-actor");
  auto instance = ServiceInstance(scope_.tenant);
  instance.id = instanceId;
  instance.globalAccountId = scope_.account;
  instance.servicePlanId = scope_.plan;
  instance.subaccountId = subId;
  instance.name = "fixture";
  instance.quotaUnits = 2;
  instance.markReady("provider-instance-ref", actor);
  candidate.instances = [instance];
  candidate.consumers = [BindingConsumerScope(scope_.tenant, scope_.account, subId, appId)];
  auto binding = PlatformServiceBinding(scope_.tenant);
  binding.id = bindingId;
  binding.globalAccountId = scope_.account;
  binding.subaccountId = subId;
  binding.serviceInstanceId = instanceId;
  binding.applicationId = appId;
  binding.markBound("provider-binding-ref", "internal-locator", actor);
  candidate.bindings = [binding];

  MigrationInventoryEvidence evidence;
  evidence.scope_ = scope_;
  evidence.sourceRevision = "source-001";
  evidence.inventoryRevision = "inventory-001";
  evidence.complete = true;
  auto observedInstance = MigrationInstanceObservation(scope_.tenant, scope_.account,
      scope_.plan, subId, instanceId, instance.environmentId, instance.status, 2,
      "provider-instance-ref");
  auto observedBinding = MigrationBindingObservation(scope_.tenant, scope_.account,
      subId, bindingId, instanceId, appId, binding.status, "provider-binding-ref");
  evidence.instances = [observedInstance];
  evidence.bindings = [observedBinding];
  auto check() {
    return reconcileMigrationInventory(scope_, "source-001", "inventory-001", candidate, evidence);
  }

  assert(check().isCompatible);
  evidence.complete = false;
  assert(has(check(), "migration.inventory.scopeOrRevision"));
  evidence.complete = true;
  evidence.inventoryRevision = "stale";
  assert(has(check(), "migration.inventory.scopeOrRevision"));
  evidence.inventoryRevision = "inventory-001";
  evidence.instances = [];
  assert(has(check(), "migration.inventory.instanceMissing"));
  evidence.instances = [observedInstance, observedInstance];
  assert(has(check(), "migration.inventory.instanceDuplicate"));
  evidence.instances = [observedInstance];
  auto extra = observedInstance;
  extra.id = ServiceInstanceId("extra");
  evidence.instances ~= extra;
  assert(has(check(), "migration.inventory.instanceSurplus"));
  evidence.instances = [observedInstance];
  evidence.instances[0].quotaUnits = 3;
  assert(has(check(), "migration.inventory.instanceMismatch"));
  evidence.instances[0] = observedInstance;
  evidence.instances[0].tenant = TenantId("foreign");
  assert(has(check(), "migration.inventory.instanceScope"));
  evidence.instances[0] = observedInstance;
  evidence.bindings = [];
  assert(has(check(), "migration.inventory.bindingMissing"));
  evidence.bindings = [observedBinding, observedBinding];
  assert(has(check(), "migration.inventory.bindingDuplicate"));
  evidence.bindings = [observedBinding];
  auto surplusBinding = observedBinding;
  surplusBinding.id = ServiceBindingId("surplus");
  evidence.bindings ~= surplusBinding;
  assert(has(check(), "migration.inventory.bindingSurplus"));
  evidence.bindings = [observedBinding];
  evidence.bindings[0].account = GlobalAccountId("foreign");
  assert(has(check(), "migration.inventory.bindingScope"));
  evidence.bindings[0] = observedBinding;
  evidence.bindings[0].providerReference = "another-ref";
  assert(has(check(), "migration.inventory.bindingMismatch"));
  evidence.bindings[0] = observedBinding;
  assert(check().isCompatible);

  // Valid empty baseline: same evidence scope and revisions are mandatory.
  candidate.instances = [];
  candidate.bindings = [];
  candidate.entitlements[1].quotaUsed = 0;
  candidate.entitlements[1].quotaRemaining = 5;
  evidence.instances = [];
  evidence.bindings = [];
  assert(check().isCompatible);
  evidence.sourceRevision = "other-source";
  assert(has(check(), "migration.inventory.scopeOrRevision"));
}
