/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.service;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

struct ServiceDto {
  string id;
  string name;
  string description;
  string classification;
  string baseUrl;
  string healthPath;
  string status;
  string health;
  string lastCheckedAt;
  string createdAt;
  string modifiedAt;
}

ServiceDto toDto(const PlatformService s) {
  ServiceDto d;
  d.id = s.id.value;
  d.name = s.name.value;
  d.description = s.description;
  d.classification = s.classification.label;
  d.baseUrl = s.endpoint.baseUrl;
  d.healthPath = s.endpoint.healthPath;
  d.status = s.status.to!string;
  d.health = s.health.to!string;
  d.lastCheckedAt = isoTime(s.lastCheckedAt);
  d.createdAt = isoTime(s.createdAt);
  d.modifiedAt = isoTime(s.modifiedAt);
  return d;
}
