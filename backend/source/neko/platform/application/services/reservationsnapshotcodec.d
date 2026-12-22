// SPDX-License-Identifier: Apache-2.0
module neko.platform.application.services.reservationsnapshotcodec;

import neko.platform.application.services.reservationsnapshot : ReservationSnapshot, ReservationAccountPlanScope,
    validateReservationSnapshot;
import neko.platform.application.services.reservationtransactions : IReservationSnapshotCodec;
import uim.domains.management : GlobalAccount, ServicePlan, AccountDirectory, Subaccount, Entitlement,
    Environment, ServiceInstance, PlatformServiceBinding, BindingConsumerScope;
import std.json : JSONValue, JSONType, parseJSON;
import std.traits : FieldNameTuple, EnumMembers;
import std.conv : to;
import std.algorithm : sort;
import std.datetime.systime : SysTime;
import std.datetime.timezone : UTC;

@safe:

/// Internal, versioned schema. Not a REST projection: includes internal
/// locators, full audit instants, and every field of the pinned entity types.
/// Uses ordered arrays, never JSON objects with ambiguous duplicate names.
final class JsonReservationSnapshotCodec : IReservationSnapshotCodec {
  enum schemaVersion = "neko.reservation.snapshot.v1";
  enum maxPayloadBytes = 16 * 1024 * 1024;

  string encode(ReservationSnapshot snapshot) {
    if (!validateReservationSnapshot(snapshot.scope_, snapshot).isValid)
      throw new Exception("Invalid reservation snapshot");
    auto payload = JSONValue([JSONValue(schemaVersion), encodeValue(snapshot)]).toString();
    if (payload.length > maxPayloadBytes)
      throw new Exception("Reservation snapshot exceeds codec size limit");
    return payload;
  }

  ReservationSnapshot decode(string payload) {
    if (payload.length == 0 || payload.length > maxPayloadBytes)
      throw new Exception("Invalid reservation snapshot payload size");
    auto envelope = expectArray(parseJSON(payload));
    if (envelope.length != 2 || expectString(envelope[0]) != schemaVersion)
      throw new Exception("Unsupported reservation snapshot schema");
    auto result = decodeValue!ReservationSnapshot(envelope[1]);
    if (!validateReservationSnapshot(result.scope_, result).isValid)
      throw new Exception("Invalid decoded reservation snapshot");
    return result;
  }
}

// Explicit v1 field order. An upstream added/removed field must fail the build,
// not be silently omitted or inserted into an already persisted schema.
private enum entityFields = ["tenantId", "id", "createdBy", "createdAt", "updatedBy", "updatedAt"];
private template schemaFields(T) {
  static if (is(T == ReservationSnapshot))
    enum schemaFields = ["scope_", "account", "plan", "directories", "subaccounts", "entitlements",
      "environments", "instances", "consumers", "bindings"];
  else static if (is(T == ReservationAccountPlanScope))
    enum schemaFields = ["domain", "tenant", "account", "plan"];
  else static if (is(T == GlobalAccount))
    enum schemaFields = entityFields ~ ["displayName", "description", "contractNumber", "licenseType",
      "status", "region", "costCenter", "companyName", "contactEmail", "maxSubaccounts",
      "currentSubaccounts", "maxDirectories", "currentDirectories", "enabledServices", "renewalDate", "customProperties"];
  else static if (is(T == ServicePlan))
    enum schemaFields = entityFields ~ ["serviceName", "serviceDisplayName", "planName", "planDisplayName",
      "description", "category", "status", "pricingModel", "isFree", "isBeta", "availableRegions",
      "maxQuota", "unit", "supportedPlatforms", "providerDisplayName", "dataCenter", "catalogUrl",
      "provisionable", "metadata"];
  else static if (is(T == AccountDirectory))
    enum schemaFields = entityFields ~ ["globalAccountId", "parentDirectoryId", "displayName", "description",
      "status", "features", "manageEntitlements", "manageAuthorizations", "labels", "customProperties"];
  else static if (is(T == Subaccount))
    enum schemaFields = entityFields ~ ["globalAccountId", "parentDirectoryId", "displayName", "description",
      "subdomain", "region", "status", "usage", "betaEnabled", "usedForProduction", "technicalName",
      "labels", "customProperties"];
  else static if (is(T == Entitlement))
    enum schemaFields = entityFields ~ ["globalAccountId", "directoryId", "subaccountId", "servicePlanId",
      "serviceName", "planName", "planDisplayName", "category", "status", "quotaAssigned", "quotaUsed",
      "quotaRemaining", "unlimited", "autoAssign", "assignedAt", "assignedBy"];
  else static if (is(T == Environment))
    enum schemaFields = entityFields ~ ["globalAccountId", "subaccountId", "name", "description", "environmentType",
      "status", "planName", "landscapeLabel", "technicalKey", "dashboardUrl", "platformRegion", "services",
      "memoryQuotaMb", "routeQuota", "serviceQuota", "parameters", "labels"];
  else static if (is(T == ServiceInstance))
    enum schemaFields = entityFields ~ ["globalAccountId", "subaccountId", "servicePlanId", "environmentId",
      "name", "status", "quotaUnits", "providerResourceReference"];
  else static if (is(T == PlatformServiceBinding))
    enum schemaFields = entityFields ~ ["globalAccountId", "subaccountId", "serviceInstanceId", "applicationId",
      "status", "providerBindingReference", "credentialReference"];
  else static if (is(T == BindingConsumerScope))
    enum schemaFields = ["tenantId", "globalAccountId", "subaccountId", "applicationId"];
  else
    static assert(0, "Type requires explicit reservation snapshot schema: " ~ T.stringof);
}

private JSONValue[] expectArray(JSONValue node) {
  if (node.type != JSONType.array)
    throw new Exception("Expected reservation schema array");
  // Phobos exposes array as an @system ref accessor. The tag is checked
  // first; return the GC-backed slice by value, never the ref into node.
  return (() @trusted => node.array)();
}

private string expectString(JSONValue node) {
  if (node.type != JSONType.string)
    throw new Exception("Expected reservation schema string");
  return node.str;
}

private T canonicalInteger(T)(JSONValue node) {
  auto text = expectString(node);
  auto value = text.to!T;
  if (value.to!string != text)
    throw new Exception("Noncanonical reservation integer");
  return value;
}

private JSONValue encodeValue(T)(T value) {
  static if (is(T == string)) {
    return JSONValue(value);
  } else static if (is(T == bool)) {
    return JSONValue(value ? "true" : "false");
  } else static if (is(T == int) || is(T == long)) {
    return JSONValue(value.to!string);
  } else static if (is(T == enum)) {
    // Reject invalid enum values on either side of the codec.
    static foreach (member; EnumMembers!T)
      if (value == member) return JSONValue(member.to!string);
    throw new Exception("Unsupported reservation enum value");
  } else static if (is(T == SysTime)) {
    // Store exact 100ns UTC instant, not locale-dependent text or timezone.
    return JSONValue(value.stdTime.to!string);
  } else static if (is(T.Representation == string)) {
    // Assigned text identifiers never accept an empty value; empty encodes init.
    return JSONValue(value.isAssigned ? value.value : "");
  } else static if (is(T == V[K], V, K)) {
    static assert(is(K == string), "Only string-keyed maps are supported");
    auto keys = value.keys;
    sort(keys);
    JSONValue[] rows = [];
    foreach (key; keys)
      rows ~= JSONValue([JSONValue(key), encodeValue(value[key])]);
    return JSONValue(rows);
  } else static if (is(T == E[], E)) {
    JSONValue[] rows = [];
    foreach (item; value) rows ~= encodeValue(item);
    return JSONValue(rows);
  } else {
    static assert(schemaFields!T.length == FieldNameTuple!T.length,
        "Reservation schema field count changed: " ~ T.stringof);
    JSONValue[] rows;
    static foreach (field; schemaFields!T)
      rows ~= encodeValue(__traits(getMember, value, field));
    return JSONValue(rows);
  }
}

private T decodeValue(T)(JSONValue node) {
  static if (is(T == string)) {
    return expectString(node);
  } else static if (is(T == bool)) {
    auto text = expectString(node);
    if (text == "true") return true;
    if (text == "false") return false;
    throw new Exception("Invalid reservation boolean");
  } else static if (is(T == int) || is(T == long)) {
    return canonicalInteger!T(node);
  } else static if (is(T == enum)) {
    auto text = expectString(node);
    static foreach (member; EnumMembers!T)
      if (text == member.to!string) return member;
    throw new Exception("Unknown reservation enum value");
  } else static if (is(T == SysTime)) {
    return SysTime(canonicalInteger!long(node), UTC());
  } else static if (is(T.Representation == string)) {
    auto text = expectString(node);
    return text.length ? T.fromValue(text) : T.init;
  } else static if (is(T == V[K], V, K)) {
    static assert(is(K == string), "Only string-keyed maps are supported");
    T result;
    foreach (entry; expectArray(node)) {
      auto pair = expectArray(entry);
      if (pair.length != 2) throw new Exception("Invalid reservation map entry");
      auto key = expectString(pair[0]);
      if ((key in result) !is null) throw new Exception("Duplicate reservation map key");
      result[key] = decodeValue!V(pair[1]);
    }
    return result;
  } else static if (is(T == E[], E)) {
    T result;
    foreach (entry; expectArray(node)) result ~= decodeValue!E(entry);
    return result;
  } else {
    static assert(schemaFields!T.length == FieldNameTuple!T.length,
        "Reservation schema field count changed: " ~ T.stringof);
    auto rows = expectArray(node);
    if (rows.length != schemaFields!T.length)
      throw new Exception("Wrong reservation record length");
    T result;
    static foreach (i, field; schemaFields!T) {
      __traits(getMember, result, field) =
          decodeValue!(typeof(__traits(getMember, result, field)))(rows[i]);
    }
    return result;
  }
}

unittest {
  import std.exception : assertThrown;
  import neko.platform.domain.enumerations.security : SecurityDomain;
  import uim.domains.management : TenantId, GlobalAccountId, ServicePlanId, SubaccountId, EntitlementId,
      ServiceInstanceId, UserId, ApplicationId, ServiceBindingId, ServiceInstanceStatus;
  import neko.platform.application.services.domainsprovisioning : ProvisioningScope;
  import neko.platform.application.services.reservationtransactions : ReservationTransactions, ReservationWriteStatus;
  import neko.platform.ports.storages.revisioned : RevisionCommitStatus;
  import neko.platform.persistence.storages.revisioned_memory : MemoryRevisionedDocumentStore;

  auto scope_ = ReservationAccountPlanScope(SecurityDomain.open,
      TenantId("t-0001"), GlobalAccountId("g-01"), ServicePlanId("p-01"));
  auto subId = SubaccountId("sub-01");
  auto target = ProvisioningScope(scope_.tenant, scope_.account, subId, scope_.plan);
  auto actor = UserId("operator-01");
  ReservationSnapshot initial;
  initial.scope_ = scope_;
  initial.account = GlobalAccount(scope_.tenant);
  initial.account.id = scope_.account;
  initial.account.customProperties = ["z": "value", "a": "00001"];
  initial.account.enabledServices = ["service-a", "service-b"];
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
  grant.quotaUsed = 2;
  grant.quotaRemaining = 3;
  initial.entitlements = [root, grant];

  auto instance = ServiceInstance(scope_.tenant);
  instance.id = ServiceInstanceId("000123");
  instance.globalAccountId = scope_.account;
  instance.servicePlanId = scope_.plan;
  instance.subaccountId = subId;
  instance.name = "pilot";
  instance.quotaUnits = 2;
  instance.markReady("provider-instance-ref", actor);
  initial.instances = [instance];
  auto consumer = BindingConsumerScope(scope_.tenant, scope_.account, subId, ApplicationId("app-01"));
  initial.consumers = [consumer];
  auto binding = PlatformServiceBinding(scope_.tenant);
  binding.id = ServiceBindingId("binding-01");
  binding.globalAccountId = scope_.account;
  binding.subaccountId = subId;
  binding.serviceInstanceId = instance.id;
  binding.applicationId = consumer.applicationId;
  binding.markBound("opaque-provider-ref", "internal-test-locator", actor);
  initial.bindings = [binding];

  auto codec = new JsonReservationSnapshotCodec;
  auto payload = codec.encode(initial);
  auto freshCodec = new JsonReservationSnapshotCodec;
  auto roundtrip = freshCodec.decode(payload);
  assert(freshCodec.encode(roundtrip) == payload);
  assert(roundtrip.instances[0].id.value == "000123");
  assert(!roundtrip.instances[0].environmentId.isAssigned);
  assert(roundtrip.bindings[0].credentialReference == "internal-test-locator");
  assert(roundtrip.bindings[0].updatedAt.stdTime == binding.updatedAt.stdTime);
  assert(roundtrip.account.customProperties["a"] == "00001");
  assertThrown(codec.decode(`["unexpected",[]]`));
  assertThrown(codec.decode(`["neko.reservation.snapshot.v1",[]]`));
  assertThrown(codec.decode(`["neko.reservation.snapshot.v1",{}]`));
  assertThrown(expectArray(JSONValue("not-an-array")));
  assertThrown(decodeValue!int(JSONValue("01")));
  assertThrown(decodeValue!ServiceInstanceStatus(JSONValue("unknown")));
  assertThrown(decodeValue!(string[string])(parseJSON(`[["x","a"],["x","b"]]`)));

  // Real serialization through the application transaction and CAS interface.
  auto store = new MemoryRevisionedDocumentStore;
  assert(store.compareAndSwap(scope_.storageKey, 0, payload).status == RevisionCommitStatus.committed);
  auto tx = new ReservationTransactions(store, freshCodec);
  auto next = ServiceInstance(scope_.tenant);
  next.id = ServiceInstanceId("000124");
  next.globalAccountId = scope_.account;
  next.subaccountId = subId;
  next.servicePlanId = scope_.plan;
  next.name = "next";
  next.quotaUnits = 3;
  assert(tx.reserveCreating(scope_, target, 1, next).status == ReservationWriteStatus.committed);
  auto finalSnapshot = (new JsonReservationSnapshotCodec).decode(store.readSnapshot(scope_.storageKey).payload);
  assert(finalSnapshot.instances.length == 2 && finalSnapshot.entitlements[1].quotaUsed == 5);
  assert(finalSnapshot.entitlements[1].quotaRemaining == 0);
  assert(finalSnapshot.bindings[0].credentialReference == "internal-test-locator");

  version (linux) {
    import std.file : tempDir, mkdirRecurse, rmdirRecurse;
    import std.path : buildPath;
    import std.uuid : randomUUID;
    import neko.platform.persistence.storages.revisioned_file : LinuxFileRevisionedDocumentStore;
    auto directory = buildPath(tempDir, "neko-codec-" ~ randomUUID().toString);
    () @trusted { mkdirRecurse(directory); }();
    scope (exit) () @trusted { rmdirRecurse(directory); }();
    auto disk = new LinuxFileRevisionedDocumentStore(directory);
    assert(disk.compareAndSwap(scope_.storageKey, 0, payload).status == RevisionCommitStatus.committed);
    auto diskTx = new ReservationTransactions(disk, new JsonReservationSnapshotCodec);
    assert(diskTx.reserveCreating(scope_, target, 1, next).status == ReservationWriteStatus.committed);
    auto reopened = new LinuxFileRevisionedDocumentStore(directory);
    auto saved = reopened.readSnapshot(scope_.storageKey);
    assert(saved.revision == 2);
    assert((new JsonReservationSnapshotCodec).decode(saved.payload).instances.length == 2);
  }
}
