// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.reservationsnapshot;

import neko.platform.domain.enumerations.security : SecurityDomain, label;
import uim.domains.management : TenantId, GlobalAccountId, ServicePlanId,
    GlobalAccount, ServicePlan, AccountDirectory, Subaccount, Entitlement,
    Environment, ServiceInstance, PlatformServiceBinding, BindingConsumerScope,
    validateServiceInstanceQuota, validateServiceBindingSnapshot;
import uim.foundation.core.validation : ValidationResult;
import std.conv : to;

@safe:

/// Trusted account/plan transaction boundary. Subaccounts share the account
/// hierarchy's quota and must never be split into separate CAS keys.
/// Construct only after resolving and authorizing the identity independently.
struct ReservationAccountPlanScope {
  SecurityDomain domain;
  TenantId tenant;
  GlobalAccountId account;
  ServicePlanId plan;

  bool isAssigned() const {
    return cast(ubyte) domain <= cast(ubyte) SecurityDomain.max &&
      tenant.isAssigned && account.isAssigned && plan.isAssigned;
  }

  /// Canonical versioned opaque key. Length prefixes preserve arbitrary text
  /// identifiers, including leading zeroes, without delimiter collisions.
  string storageKey() const {
    if (!isAssigned)
      throw new Exception("Resolved account/plan reservation scope is required");
    return "neko.reservation.v1:" ~ segment(domain.label) ~ segment(tenant.value) ~
      segment(account.value) ~ segment(plan.value);
  }
}

private string segment(string value) {
  return value.length.to!string ~ ":" ~ value;
}

/// Complete typed account/plan candidate; no second domain entity model.
/// All arrays must originate from the same authoritative revision, not from
/// independently read repositories. Credential locators are internal only.
struct ReservationSnapshot {
  ReservationAccountPlanScope scope_;
  GlobalAccount account;
  ServicePlan plan;
  AccountDirectory[] directories;
  Subaccount[] subaccounts;
  Entitlement[] entitlements;
  Environment[] environments;
  ServiceInstance[] instances;
  BindingConsumerScope[] consumers;
  PlatformServiceBinding[] bindings;
}

/// Run both Domains validators over one typed candidate before any persistence.
/// Cannot establish completeness, actor authorization, provider confirmation or
/// lifecycle transition legality from a single proposed snapshot alone.
ValidationResult validateReservationSnapshot(const ReservationAccountPlanScope trusted,
    const ref ReservationSnapshot snapshot) {
  ValidationResult result;
  if (!trusted.isAssigned || !snapshot.scope_.isAssigned ||
      trusted != snapshot.scope_ || snapshot.account.id != trusted.account ||
      snapshot.plan.id != trusted.plan) {
    result.addError("neko.reservation.scope", "scope", "Snapshot must match the resolved account/plan scope");
    return result;
  }
  result = validateServiceInstanceQuota(trusted.tenant, snapshot.account, snapshot.plan,
      snapshot.directories, snapshot.subaccounts, snapshot.entitlements,
      snapshot.environments, snapshot.instances);
  if (!result.isValid) return result;

  bool[string] subaccounts;
  foreach (ref sub; snapshot.subaccounts) subaccounts[sub.id.value] = true;

  // Consumers are scoped by subaccount + application. Validate even consumers
  // with no current bindings, and never accept duplicate resolved identities.
  bool[string] consumerKeys;
  const(BindingConsumerScope)[][string] consumersBySubaccount;
  foreach (ref consumer; snapshot.consumers) {
    if (consumer.tenantId != trusted.tenant || consumer.globalAccountId != trusted.account ||
        !consumer.subaccountId.isAssigned || !consumer.applicationId.isAssigned ||
        (consumer.subaccountId.value in subaccounts) is null) {
      result.addError("neko.reservation.consumer.scope", "consumers", "Consumer is outside the account or missing a resolved identity");
      continue;
    }
    auto key = segment(consumer.subaccountId.value) ~ segment(consumer.applicationId.value);
    if ((key in consumerKeys) !is null)
      result.addError("neko.reservation.consumer.duplicate", "consumers", "Duplicate scoped consumer");
    consumerKeys[key] = true;
    consumersBySubaccount[consumer.subaccountId.value] ~= consumer;
  }

  bool[string] instanceIds;
  foreach (ref instance; snapshot.instances) instanceIds[instance.id.value] = true;
  bool[string] bindingIds;
  const(PlatformServiceBinding)[][string] bindingsByInstance;
  foreach (ref binding; snapshot.bindings) {
    if (!binding.serviceInstanceId.isAssigned || (binding.serviceInstanceId.value in instanceIds) is null) {
      result.addError("neko.reservation.binding.orphan", "bindings", "Binding must reference an instance in the complete snapshot");
      continue;
    }
    if (!binding.id.isAssigned || (binding.id.value in bindingIds) !is null)
      result.addError("neko.reservation.binding.identity", "bindings", "Binding identity must be assigned and unique across the snapshot");
    else
      bindingIds[binding.id.value] = true;
    bindingsByInstance[binding.serviceInstanceId.value] ~= binding;
  }
  if (!result.isValid) return result;

  foreach (ref instance; snapshot.instances) {
    const(BindingConsumerScope)[] consumers;
    const(PlatformServiceBinding)[] bindings;
    if (auto found = instance.subaccountId.value in consumersBySubaccount) consumers = *found;
    if (auto found = instance.id.value in bindingsByInstance) bindings = *found;
    auto local = validateServiceBindingSnapshot(trusted.tenant, trusted.account,
        instance.subaccountId, instance, consumers, bindings);
    foreach (issue; local.issues) {
      issue.field = "instance[" ~ instance.id.value ~ "]." ~ issue.field;
      result.add(issue);
    }
  }
  return result;
}

unittest {
  import std.exception : assertThrown;
  import uim.domains.management : SubaccountId, EntitlementId, ServiceInstanceId,
    ApplicationId, ServiceBindingId, UserId;
  import neko.platform.application.services.domainsprovisioning : applyLegacyQuotaAmount;

  auto scope_ = ReservationAccountPlanScope(SecurityDomain.open,
      TenantId("tenant-0001"), GlobalAccountId("account-01"), ServicePlanId("plan-01"));
  auto other = scope_;
  other.domain = SecurityDomain.secret;
  assert(scope_.storageKey != other.storageKey);
  other = scope_;
  other.tenant = TenantId("tenant-0002");
  assert(scope_.storageKey != other.storageKey);
  other = scope_;
  other.plan = ServicePlanId("plan-1");
  assert(scope_.storageKey != other.storageKey);
  auto a = scope_;
  auto b = scope_;
  a.tenant = TenantId("a:b"); a.account = GlobalAccountId("c");
  b.tenant = TenantId("a"); b.account = GlobalAccountId("b:c");
  assert(a.storageKey != b.storageKey);
  assertThrown(ReservationAccountPlanScope.init.storageKey);

  ReservationSnapshot complete;
  complete.scope_ = scope_;
  complete.account = GlobalAccount(scope_.tenant);
  complete.account.id = scope_.account;
  complete.plan = ServicePlan(scope_.tenant);
  complete.plan.id = scope_.plan;
  complete.plan.maxQuota = 10;
  auto sub = Subaccount(scope_.tenant);
  sub.id = SubaccountId("sub-01");
  sub.globalAccountId = scope_.account;
  complete.subaccounts = [sub];

  auto root = Entitlement(scope_.tenant);
  root.id = EntitlementId("root");
  root.globalAccountId = scope_.account;
  root.servicePlanId = scope_.plan;
  assert(applyLegacyQuotaAmount(10, root).isValid);
  auto grant = root;
  grant.id = EntitlementId("001");
  grant.subaccountId = sub.id;
  assert(applyLegacyQuotaAmount(5, grant).isValid);
  grant.quotaUsed = 2;
  complete.entitlements = [root, grant];

  auto instance = ServiceInstance(scope_.tenant);
  instance.id = ServiceInstanceId("000123");
  instance.globalAccountId = scope_.account;
  instance.subaccountId = sub.id;
  instance.servicePlanId = scope_.plan;
  instance.name = "pilot";
  instance.quotaUnits = 2;
  auto actor = UserId("operator");
  instance.markReady("provider-instance-ref", actor);
  complete.instances = [instance];
  auto consumer = BindingConsumerScope(scope_.tenant, scope_.account, sub.id, ApplicationId("app-01"));
  complete.consumers = [consumer];
  auto binding = PlatformServiceBinding(scope_.tenant);
  binding.id = ServiceBindingId("binding-01");
  binding.globalAccountId = scope_.account;
  binding.subaccountId = sub.id;
  binding.serviceInstanceId = instance.id;
  binding.applicationId = consumer.applicationId;
  binding.markBound("provider-binding-ref", "internal-locator", actor);
  complete.bindings = [binding];

  assert(validateReservationSnapshot(scope_, complete).isValid);
  assert(!validateReservationSnapshot(other, complete).isValid);
  auto bad = complete;
  bad.entitlements = complete.entitlements.dup;
  bad.entitlements[1].quotaUsed = 0;
  assert(!validateReservationSnapshot(scope_, bad).isValid);
  bad = complete;
  bad.bindings = [binding, binding];
  assert(!validateReservationSnapshot(scope_, bad).isValid);
  bad = complete;
  bad.bindings = complete.bindings.dup;
  bad.bindings[0].serviceInstanceId = ServiceInstanceId("missing");
  assert(!validateReservationSnapshot(scope_, bad).isValid);
  bad = complete;
  bad.consumers = [consumer, consumer];
  assert(!validateReservationSnapshot(scope_, bad).isValid);

  // The quota remains reserved during cleanup; live bindings prevent it.
  bad = complete;
  bad.instances = complete.instances.dup;
  bad.instances[0].beginDeletion(actor);
  assert(!validateReservationSnapshot(scope_, bad).isValid);
  bad.bindings = complete.bindings.dup;
  bad.bindings[0].beginUnbinding(actor);
  bad.bindings[0].confirmUnbound(actor);
  assert(validateReservationSnapshot(scope_, bad).isValid);
}
