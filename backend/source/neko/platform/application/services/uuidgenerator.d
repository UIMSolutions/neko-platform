/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
/// Application-wide services: default implementations of the clock and the
/// id generator, plus a fixed clock / sequential ids for tests.
module neko.platform.application.services.uuidgenerator;

public import uim.foundation.core.uuid : UuidGenerator;

@safe unittest {
    import neko.platform.ports.services.idgenerator : IIdGenerator;
    import std.uuid : UUID;
    IIdGenerator generator = new UuidGenerator;
    auto id = generator.newId();
    assert(UUID(id).toString() == id);
}
