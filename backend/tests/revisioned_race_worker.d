// SPDX-License-Identifier: Apache-2.0
// Test-only executable, never included in the platform runtime.
module revisioned_race_worker;

import neko.platform.persistence.storages.revisioned_file : LinuxFileRevisionedDocumentStore;
import neko.platform.ports.storages.revisioned : RevisionCommitStatus;
import std.stdio : stdin, stdout, writeln;
import std.string : strip;

int main(string[] args) {
  if (args.length != 5)
    return 2;
  auto storage = new LinuxFileRevisionedDocumentStore(args[2]);
  if (args[1] == "typed-seed" || args[1] == "typed-read" ||
      args[1] == "typed-race" || args[1] == "typed-crash-after")
    return typedWorker(storage, args);
  auto snapshot = storage.readSnapshot(args[3]);
  if (args[1] == "read") {
    writeln(snapshot.revision, "\t", snapshot.payload);
    return 0;
  }
  if (args[1] != "race")
    return 2;

  // The driver waits for both workers to read before releasing either.
  writeln("ready\t", snapshot.revision);
  stdout.flush();
  if (stdin.readln.strip != "go")
    return 2;
  auto result = storage.compareAndSwap(args[3], snapshot.revision, args[4]);
  final switch (result.status) {
    case RevisionCommitStatus.committed:
      writeln("committed\t", result.revision);
      return 0;
    case RevisionCommitStatus.conflict:
      writeln("conflict\t", result.revision);
      return 0;
    case RevisionCommitStatus.invalid:
    case RevisionCommitStatus.exhausted:
      return 3;
  }
}

import neko.platform.domain.enumerations.security : SecurityDomain;
import neko.platform.application.services.reservationsnapshot : ReservationAccountPlanScope, ReservationSnapshot;
import neko.platform.application.services.reservationsnapshotcodec : JsonReservationSnapshotCodec;
import neko.platform.application.services.reservationtransactions : ReservationTransactions, ReservationWriteStatus;
import neko.platform.application.services.domainsprovisioning : ProvisioningScope;
import uim.domains.management : TenantId, GlobalAccountId, ServicePlanId, SubaccountId, GlobalAccount,
    ServicePlan, Subaccount, Entitlement, EntitlementId, ServiceInstanceId, ServiceInstance,
    BindingConsumerScope, ApplicationId, PlatformServiceBinding, ServiceBindingId, UserId;
import std.conv : to;
import std.array : join;

private int typedWorker(LinuxFileRevisionedDocumentStore storage, string[] args) {
  auto scope_ = ReservationAccountPlanScope(SecurityDomain.open,
      TenantId("t-0001"), GlobalAccountId("g-01"), ServicePlanId("p-01"));
  auto subId = SubaccountId("sub-01");
  auto target = ProvisioningScope(scope_.tenant, scope_.account, subId, scope_.plan);
  auto codec = new JsonReservationSnapshotCodec;
  auto key = scope_.storageKey;

  ServiceInstance makeInstance(string id, int units) {
    auto instance = ServiceInstance(scope_.tenant);
    instance.id = ServiceInstanceId(id);
    instance.globalAccountId = scope_.account;
    instance.servicePlanId = scope_.plan;
    instance.subaccountId = subId;
    instance.name = "typed-test";
    instance.quotaUnits = units;
    return instance;
  }

  if (args[1] == "typed-seed") {
    ReservationSnapshot initial;
    initial.scope_ = scope_;
    initial.account = GlobalAccount(scope_.tenant);
    initial.account.id = scope_.account;
    initial.account.customProperties = ["fixture": "00001"];
    initial.plan = ServicePlan(scope_.tenant);
    initial.plan.id = scope_.plan;
    initial.plan.maxQuota = 10;
    auto sub = Subaccount(scope_.tenant);
    sub.id = subId;
    sub.globalAccountId = scope_.account;
    initial.subaccounts = [sub];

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
    grant.quotaUsed = 1;
    grant.quotaRemaining = 4;
    initial.entitlements = [root, grant];

    auto instance = makeInstance("000100", 1);
    auto actor = UserId("fixture-actor");
    instance.markReady("fixture-instance-ref", actor);
    initial.instances = [instance];
    auto consumer = BindingConsumerScope(scope_.tenant, scope_.account, subId, ApplicationId("app-01"));
    initial.consumers = [consumer];
    auto binding = PlatformServiceBinding(scope_.tenant);
    binding.id = ServiceBindingId("binding-01");
    binding.globalAccountId = scope_.account;
    binding.subaccountId = subId;
    binding.serviceInstanceId = instance.id;
    binding.applicationId = consumer.applicationId;
    binding.markBound("fixture-binding-ref", "opaque-fixture-locator", actor);
    initial.bindings = [binding];

    auto seeded = storage.compareAndSwap(key, 0, codec.encode(initial));
    if (seeded.status != RevisionCommitStatus.committed || seeded.revision != 1)
      return 3;
    writeln("seeded\t", seeded.revision);
    return 0;
  }

  auto current = storage.readSnapshot(key);
  if (!current.exists) return 3;
  auto snapshot = codec.decode(current.payload);
  // Check unrelated state survives every reopen; never print internal locators.
  if (snapshot.scope_ != scope_ || snapshot.bindings.length != 1 ||
      snapshot.bindings[0].credentialReference != "opaque-fixture-locator" ||
      snapshot.account.customProperties.get("fixture", "") != "00001")
    return 3;
  if (args[1] == "typed-read") {
    string[] ids;
    foreach (ref instance; snapshot.instances) ids ~= instance.id.value;
    writeln(current.revision, "\t", snapshot.entitlements[1].quotaUsed, "\t",
        snapshot.entitlements[1].quotaRemaining, "\t", ids.join(","));
    return 0;
  }

  // Read before releasing the process, so both callers use the same revision.
  writeln("ready\t", current.revision);
  stdout.flush();
  if (stdin.readln.strip != "go") return 2;
  auto transaction = new ReservationTransactions(storage, codec);
  auto result = transaction.reserveCreating(scope_, target, current.revision,
      makeInstance(args[3], args[4].to!int));
  writeln(result.status.to!string, "\t", result.revision);
  stdout.flush();
  if (args[1] == "typed-crash-after") {
    if (result.status != ReservationWriteStatus.committed) return 3;
    // The test kills this process while it is waiting after a successful CAS.
    if (stdin.readln.strip != "finish") return 2;
  }
  return 0;
}
