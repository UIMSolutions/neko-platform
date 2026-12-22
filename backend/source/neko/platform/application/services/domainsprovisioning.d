// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.domainsprovisioning;

// Explicit imports keep Domains types out of the Neko domain model and avoid
// collisions with the existing catalogue and Landscape types.
import uim.domains.management : TenantId, GlobalAccountId, SubaccountId, ServicePlanId,
    ServiceInstanceId, EntitlementId, GlobalAccount, AccountDirectory, Subaccount,
    ServicePlan, Entitlement, Environment, ServiceInstance, ServiceInstanceStatus,
    ServicePlanStatus, SubaccountStatus, EnvironmentStatus, validateServiceInstanceQuota;
import uim.foundation.core.validation : ValidationResult;
import neko.platform.domain.entities.landscape : unlimited;

/// Resolved by the application from an authoritative identity mapping. A local
/// Neko tenant key (including "default") is not this globally scoped identity.
/// This value is not proof of authorization.
struct ProvisioningScope {
  TenantId tenant;
  GlobalAccountId account;
  SubaccountId subaccount;
  ServicePlanId plan;
}

/// Opt-in legacy grant amount conversion. Do not copy billing usage into
/// quotaUsed; that field is reconciled with live reservations separately.
/// No mutation on invalid input, no truncation or synthesized unlimited grants.
ValidationResult applyLegacyQuotaAmount(long legacyQuota, ref Entitlement grant) @safe {
  ValidationResult result;
  if (legacyQuota == unlimited) {
    grant.unlimited = true;
    grant.quotaAssigned = 0;
  } else if (legacyQuota <= 0 || legacyQuota > int.max) {
    result.addError("neko.quota.amount", "quota", "Finite provisioned quota must be positive and fit the Domains int range");
  } else {
    grant.unlimited = false;
    grant.quotaAssigned = cast(int) legacyQuota;
  }
  return result;
}

/// Check a proposed creating instance within the complete authorized account/plan
/// snapshot. Caller resolves identity, authorizes actor/security domain and
/// ensures atomic persistence with quotaUsed already reconciled to candidate state.
/// Successful validation grants no permission, allocates nothing and calls no provider.
ValidationResult validateProvisioningCandidate(const ProvisioningScope scope_,
    ServiceInstanceId candidate, const ref GlobalAccount account,
    const ServicePlan plan, const AccountDirectory[] directories,
    const Subaccount[] subaccounts, const Entitlement[] entitlements,
    const Environment[] environments, const ServiceInstance[] instances) @safe {
  ValidationResult result;
  if (!scope_.tenant.isAssigned || !scope_.account.isAssigned ||
      !scope_.subaccount.isAssigned || !scope_.plan.isAssigned ||
      account.id != scope_.account || plan.id != scope_.plan) {
    result.addError("neko.provision.scope", "scope", "Explicit resolved tenant, account, subaccount and plan are required");
    return result;
  }
  result = validateServiceInstanceQuota(scope_.tenant, account, plan,
      directories, subaccounts, entitlements, environments, instances);
  if (!result.isValid) return result;

  if (!plan.provisionable || plan.status != ServicePlanStatus.active)
    result.addError("neko.provision.plan", "plan", "Plan does not permit new provisioning");
  bool activeTarget;
  foreach (ref subaccount; subaccounts)
    if (subaccount.id == scope_.subaccount && subaccount.status == SubaccountStatus.active)
      activeTarget = true;
  if (!activeTarget)
    result.addError("neko.provision.subaccount", "scope.subaccount", "Active target subaccount is required");

  bool found;
  if (candidate.isAssigned) {
    foreach (ref instance; instances) {
      if (instance.id != candidate) continue;
      found = true;
      if (instance.subaccountId != scope_.subaccount ||
          instance.status != ServiceInstanceStatus.creating ||
          instance.providerResourceReference.length != 0) {
        result.addError("neko.provision.candidate", "candidate", "New instance must be creating in the trusted target without a provider reference");
        continue;
      }
      if (instance.environmentId.isAssigned) {
        bool ready;
        foreach (ref env; environments)
          if (env.id == instance.environmentId && env.subaccountId == scope_.subaccount &&
              env.status == EnvironmentStatus.active)
            ready = true;
        if (!ready)
          result.addError("neko.provision.environment", "candidate.environmentId", "Referenced environment is not active");
      }
    }
  }
  if (!found)
    result.addError("neko.provision.missing", "candidate", "Candidate must be present in the complete snapshot");
  return result;
}

@safe unittest {
  import uim.domains.management : UserId;
  bool hasIssue(ValidationResult result, string code) {
    foreach (issue; result.issues)
      if (issue.code == code) return true;
    return false;
  }

  auto scope_ = ProvisioningScope(TenantId("tenant-0001"), GlobalAccountId("account-01"),
      SubaccountId("sub-01"), ServicePlanId("plan-01"));
  auto account = GlobalAccount(scope_.tenant);
  account.id = scope_.account;
  auto plan = ServicePlan(scope_.tenant);
  plan.id = scope_.plan;
  plan.maxQuota = 10;
  auto sub = Subaccount(scope_.tenant);
  sub.id = scope_.subaccount;
  sub.globalAccountId = scope_.account;
  auto root = Entitlement(scope_.tenant);
  root.id = EntitlementId("root");
  root.globalAccountId = scope_.account;
  root.servicePlanId = scope_.plan;
  assert(applyLegacyQuotaAmount(10, root).isValid && root.quotaAssigned == 10);
  auto grant = root;
  grant.id = EntitlementId("001");
  grant.subaccountId = scope_.subaccount;
  assert(applyLegacyQuotaAmount(5, grant).isValid && !grant.unlimited);
  grant.quotaUsed = 2;

  auto instance = ServiceInstance(scope_.tenant);
  instance.id = ServiceInstanceId("000123");
  instance.globalAccountId = scope_.account;
  instance.subaccountId = scope_.subaccount;
  instance.servicePlanId = scope_.plan;
  instance.name = "pilot";
  instance.quotaUnits = 2;
  assert(instance.id.value == "000123");
  assert(validateProvisioningCandidate(scope_, instance.id, account, plan, [], [sub],
      [root, grant], [], [instance]).isValid);

  assert(hasIssue(validateProvisioningCandidate(scope_, ServiceInstanceId("not-found"), account, plan,
      [], [sub], [root, grant], [], [instance]), "neko.provision.missing"));
  auto disabled = sub;
  disabled.status = SubaccountStatus.suspended;
  assert(hasIssue(validateProvisioningCandidate(scope_, instance.id, account, plan,
      [], [disabled], [root, grant], [], [instance]), "neko.provision.subaccount"));

  auto changed = grant;
  changed.quotaUsed = 0;
  assert(hasIssue(validateProvisioningCandidate(scope_, instance.id, account, plan, [], [sub],
      [root, changed], [], [instance]), "instanceQuota.usageMismatch"));
  auto foreignScope = scope_;
  foreignScope.tenant = TenantId("tenant-0002");
  assert(!validateProvisioningCandidate(foreignScope, instance.id, account, plan, [], [sub],
      [root, grant], [], [instance]).isValid);
  auto otherTarget = scope_;
  otherTarget.subaccount = SubaccountId("foreign");
  assert(!validateProvisioningCandidate(otherTarget, instance.id, account, plan, [], [sub],
      [root, grant], [], [instance]).isValid);
  plan.provisionable = false;
  assert(hasIssue(validateProvisioningCandidate(scope_, instance.id, account, plan, [], [sub],
      [root, grant], [], [instance]), "neko.provision.plan"));
  plan.provisionable = true;

  // Cleanup uncertainty must retain quota, but a failed instance is not
  // a new creating candidate. Reuse the Domains validator for the lifecycle.
  auto actor = UserId("operator");
  instance.markOperationFailed(actor);
  assert(validateServiceInstanceQuota(scope_.tenant, account, plan, [], [sub],
      [root, grant], [], [instance]).isValid);
  assert(hasIssue(validateProvisioningCandidate(scope_, instance.id, account, plan, [], [sub],
      [root, grant], [], [instance]), "neko.provision.candidate"));
  instance.beginDeletion(actor);
  instance.markDeletionFailed(actor);
  assert(validateServiceInstanceQuota(scope_.tenant, account, plan, [], [sub],
      [root, grant], [], [instance]).isValid);
  instance.beginDeletion(actor);
  instance.confirmDeleted(actor);
  grant.quotaUsed = 0;
  assert(validateServiceInstanceQuota(scope_.tenant, account, plan, [], [sub],
      [root, grant], [], [instance]).isValid);

  assert(!applyLegacyQuotaAmount(cast(long) int.max + 1, grant).isValid);
  assert(!applyLegacyQuotaAmount(-2, grant).isValid);
  assert(!applyLegacyQuotaAmount(0, grant).isValid);
  assert(grant.quotaAssigned == 5 && !grant.unlimited);
  assert(applyLegacyQuotaAmount(unlimited, grant).isValid && grant.unlimited && grant.quotaAssigned == 0);
}
