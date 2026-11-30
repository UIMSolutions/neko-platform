/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.file;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:


/// Metadata of a file in a subaccount's library.
struct FileDto {
  string id;
  /// Key of the subaccount whose library holds it.
  string subaccount;
  string name;
  string contentType;
  /// "document" | "image" | "audio" | "video" | "archive" | "other"
  string kind;
  long size;
  string sha256;
  string description;
  bool isPublic;
  /// Shown in place by browsers (raster images, audio, video, PDF).
  bool inline;
  string uploadedBy;
  string createdAt;
  string modifiedAt;

  /// Address for downloads without signing in (only served while the file is public).
  string publicUrl() const pure {
    import std.uri : encodeComponent;

    return "/media/" ~ subaccount ~ "/" ~ id ~ "/" ~ (() @trusted => encodeComponent(name))();
  }
}


FileDto toDto(const StoredFile f) {
  FileDto d;
  d.id = f.id.value;
  d.subaccount = f.subaccount;
  d.name = f.name;
  d.contentType = f.contentType;
  d.kind = f.kind.to!string;
  d.size = f.size;
  d.sha256 = f.sha256;
  d.description = f.description;
  d.isPublic = f.isPublic;
  d.inline = f.inlineSafe;
  d.uploadedBy = f.uploadedBy;
  d.createdAt = isoTime(f.createdAt);
  d.modifiedAt = isoTime(f.modifiedAt);
  return d;
}