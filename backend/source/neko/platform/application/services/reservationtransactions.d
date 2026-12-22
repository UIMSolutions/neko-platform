// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.reservationtransactions;

import neko.platform.application.services.reservationsnapshot : ReservationAccountPlanScope,
    ReservationSnapshot, validateReservationSnapshot;
import neko.platform.application.services.domainsprovisioning : ProvisioningScope,
    validateProvisioningCandidate;
import neko.platform.ports.storages.revisioned : IRevisionedDocumentStore, RevisionCommitStatus;
import uim.domains.management : ServiceInstance, ServiceInstanceStatus;
import uim.foundation.core.validation : ValidationResult;

@safe:

/// Internal codec contract: lossless, versioned encoding of the complete
/// snapshot including internal credential locators, not public entity JSON.
/// Decode must return an independently owned value or throw on invalid input.
/// A production codec is deliberately not supplied by this pilot.
interface IReservationSnapshotCodec {
  /// Must not mutate the supplied snapshot or its arrays.
  string encode(ReservationSnapshot snapshot);
  ReservationSnapshot decode(string payload);
}

enum ReservationWriteStatus {
  invalid,
  missing,
  conflict,
  exhausted,
  committed
}

struct ReservationWriteResult {
  ReservationWriteStatus status;
  ulong revision;
  ValidationResult validation;
}

/// Opt-in application transaction. The caller must independently resolve and
/// authorize the account/plan and target subaccount within the deployment
/// domain. No provider operation, runtime wiring, or initialization fallback.
final class ReservationTransactions {
  private IRevisionedDocumentStore store;
  private IReservationSnapshotCodec codec;

  this(IRevisionedDocumentStore store, IReservationSnapshotCodec codec) {
    if (store is null || codec is null)
      throw new Exception("Reservation storage and internal codec are required");
    this.store = store;
    this.codec = codec;
  }

  /// Reserve capacity for exactly one new creating instance against an existing
  /// authorized baseline. The caller supplies the observed revision and
  /// explicitly resolved target; never retry conflicts or rebase implicitly.
  ReservationWriteResult reserveCreating(const ReservationAccountPlanScope trusted,
      const ProvisioningScope target, ulong expectedRevision, ServiceInstance candidate) {
    if (!trusted.isAssigned || target.tenant != trusted.tenant ||
        target.account != trusted.account || target.plan != trusted.plan ||
        !target.subaccount.isAssigned || !candidate.id.isAssigned ||
        candidate.tenantId != trusted.tenant || candidate.globalAccountId != trusted.account ||
        candidate.servicePlanId != trusted.plan || candidate.subaccountId != target.subaccount ||
        candidate.status != ServiceInstanceStatus.creating ||
        candidate.providerResourceReference.length || candidate.quotaUnits <= 0) {
      return invalid(0, "neko.reservation.candidate", "Candidate must be a new creating instance in the resolved target");
    }

    auto key = trusted.storageKey;
    auto current = store.readSnapshot(key);
    if (!current.exists)
      return ReservationWriteResult(ReservationWriteStatus.missing, 0);
    if (expectedRevision != current.revision)
      return ReservationWriteResult(ReservationWriteStatus.conflict, current.revision);
    if (current.revision == ulong.max)
      return ReservationWriteResult(ReservationWriteStatus.exhausted, current.revision);

    // Reject invalid stored state before deriving a new one. Do not repair,
    // trust partial data or silently reset quotas on a failed decode.
    auto snapshot = codec.decode(current.payload);
    auto validation = validateReservationSnapshot(trusted, snapshot);
    if (!validation.isValid)
      return ReservationWriteResult(ReservationWriteStatus.invalid, current.revision, validation);
    foreach (ref existing; snapshot.instances)
      if (existing.id == candidate.id)
        return invalid(current.revision, "neko.reservation.duplicate", "Instance identity already exists");

    // Preserve all other data. Only the matching consuming grant's local
    // usage and new instance are changed, inside the same CAS payload.
    snapshot.entitlements = snapshot.entitlements.dup;
    snapshot.instances = snapshot.instances.dup;
    size_t matches;
    foreach (ref grant; snapshot.entitlements) {
      if (!grant.consumesQuota || grant.subaccountId != target.subaccount) continue;
      ++matches;
      if (cast(long) grant.quotaUsed + candidate.quotaUnits > int.max)
        return invalid(current.revision, "neko.reservation.range", "Reservation would overflow supported usage");
      grant.quotaUsed += candidate.quotaUnits;
      grant.quotaRemaining = grant.quotaAssigned > grant.quotaUsed ? grant.quotaAssigned - grant.quotaUsed : 0;
    }
    if (matches != 1)
      return invalid(current.revision, "neko.reservation.grant", "Exactly one consuming target grant is required");

    snapshot.instances ~= candidate;
    validation = validateReservationSnapshot(trusted, snapshot);
    if (validation.isValid)
      validation = validateProvisioningCandidate(target, candidate.id, snapshot.account,
          snapshot.plan, snapshot.directories, snapshot.subaccounts,
          snapshot.entitlements, snapshot.environments, snapshot.instances);
    if (!validation.isValid)
      return ReservationWriteResult(ReservationWriteStatus.invalid, current.revision, validation);

    auto payload = codec.encode(snapshot);
    if (!payload.length)
      return invalid(current.revision, "neko.reservation.encoding", "Internal codec returned an empty payload");
    // All participating writers share the account/plan key. Even if another
    // writer committed since readSnapshot, CAS prevents replacing its state.
    auto committed = store.compareAndSwap(key, current.revision, payload);
    final switch (committed.status) {
      case RevisionCommitStatus.committed:
        return ReservationWriteResult(ReservationWriteStatus.committed, committed.revision);
      case RevisionCommitStatus.conflict:
        return ReservationWriteResult(ReservationWriteStatus.conflict, committed.revision);
      case RevisionCommitStatus.exhausted:
        return ReservationWriteResult(ReservationWriteStatus.exhausted, committed.revision);
      case RevisionCommitStatus.invalid:
        return invalid(committed.revision, "neko.reservation.storage", "Storage rejected the candidate");
    }
  }

  private static ReservationWriteResult invalid(ulong revision, string code, string message) {
    ValidationResult result;
    result.addError(code, "reservation", message);
    return ReservationWriteResult(ReservationWriteStatus.invalid, revision, result);
  }
}

version (unittest) {
  import std.conv : to;
  // A deliberately volatile test double; tokens are not a persisted codec.
  private final class FixtureSnapshotCodec : IReservationSnapshotCodec {
    private ReservationSnapshot[] fixtures;
    private static ReservationSnapshot copyOf(ReservationSnapshot snapshot) {
      // Only this fixture's simple entities are used. The production contract
      // requires a lossless independent deep decode after process restart.
      ReservationSnapshot copy;
      copy.scope_ = snapshot.scope_;
      copy.account = snapshot.account;
      copy.plan = snapshot.plan;
      copy.directories = snapshot.directories.dup;
      copy.subaccounts = snapshot.subaccounts.dup;
      copy.entitlements = snapshot.entitlements.dup;
      copy.environments = snapshot.environments.dup;
      copy.instances = snapshot.instances.dup;
      copy.consumers = snapshot.consumers.dup;
      copy.bindings = snapshot.bindings.dup;
      return copy;
    }
    string encode(ReservationSnapshot snapshot) {
      fixtures ~= copyOf(snapshot);
      return fixtures.length.to!string;
    }
    ReservationSnapshot decode(string payload) {
      auto index = payload.to!size_t;
      if (index == 0 || index > fixtures.length)
        throw new Exception("Unknown fixture snapshot");
      return copyOf(fixtures[index - 1]);
    }
  }
}

unittest {
  import neko.platform.domain.enumerations.security : SecurityDomain;
  import neko.platform.persistence.storages.revisioned_memory : MemoryRevisionedDocumentStore;
  import uim.domains.management : TenantId, GlobalAccountId, ServicePlanId, SubaccountId,
    GlobalAccount, ServicePlan, Subaccount, Entitlement, EntitlementId, ServiceInstanceId;

  auto scope_ = ReservationAccountPlanScope(SecurityDomain.open,
      TenantId("t-0001"), GlobalAccountId("g-01"), ServicePlanId("p-01"));
  auto target = ProvisioningScope(scope_.tenant, scope_.account, SubaccountId("sub-01"), scope_.plan);
  ReservationSnapshot initial;
  initial.scope_ = scope_;
  initial.account = GlobalAccount(scope_.tenant);
  initial.account.id = scope_.account;
  initial.plan = ServicePlan(scope_.tenant);
  initial.plan.id = scope_.plan;
  initial.plan.maxQuota = 10;
  auto sub = Subaccount(scope_.tenant);
  sub.id = target.subaccount;
  sub.globalAccountId = scope_.account;
  initial.subaccounts = [sub];
  auto root = Entitlement(scope_.tenant);
  root.id = EntitlementId("root");
  root.globalAccountId = scope_.account;
  root.servicePlanId = scope_.plan;
  root.quotaAssigned = 10;
  auto grant = root;
  grant.id = EntitlementId("grant");
  grant.subaccountId = sub.id;
  grant.quotaAssigned = 5;
  initial.entitlements = [root, grant];
  assert(validateReservationSnapshot(scope_, initial).isValid);

  auto store = new MemoryRevisionedDocumentStore;
  auto codec = new FixtureSnapshotCodec;
  auto service = new ReservationTransactions(store, codec);
  auto instance = ServiceInstance(scope_.tenant);
  instance.id = ServiceInstanceId("000123");
  instance.globalAccountId = scope_.account;
  instance.servicePlanId = scope_.plan;
  instance.subaccountId = sub.id;
  instance.name = "pilot";
  instance.quotaUnits = 3;
  assert(service.reserveCreating(scope_, target, 0, instance).status == ReservationWriteStatus.missing);
  assert(store.compareAndSwap(scope_.storageKey, 0, codec.encode(initial)).status == RevisionCommitStatus.committed);

  auto first = service.reserveCreating(scope_, target, 1, instance);
  assert(first.status == ReservationWriteStatus.committed && first.revision == 2);
  auto persisted = codec.decode(store.readSnapshot(scope_.storageKey).payload);
  assert(persisted.instances.length == 1 && persisted.instances[0].id == instance.id);
  assert(persisted.entitlements[1].quotaUsed == 3 && initial.entitlements[1].quotaUsed == 0);

  auto next = instance;
  next.id = ServiceInstanceId("000124");
  assert(service.reserveCreating(scope_, target, 1, next).status == ReservationWriteStatus.conflict);
  assert(service.reserveCreating(scope_, target, 2, instance).status == ReservationWriteStatus.invalid);
  assert(service.reserveCreating(scope_, target, 2, next).status == ReservationWriteStatus.invalid);
  assert(store.readSnapshot(scope_.storageKey).revision == 2);
  next.quotaUnits = 2;
  assert(service.reserveCreating(scope_, target, 2, next).status == ReservationWriteStatus.committed);
  persisted = codec.decode(store.readSnapshot(scope_.storageKey).payload);
  assert(persisted.entitlements[1].quotaUsed == 5 && persisted.instances.length == 2);

  auto foreign = target;
  foreign.tenant = TenantId("t-0002");
  assert(service.reserveCreating(scope_, foreign, 3, next).status == ReservationWriteStatus.invalid);
  assert(store.readSnapshot(scope_.storageKey).revision == 3);
}
