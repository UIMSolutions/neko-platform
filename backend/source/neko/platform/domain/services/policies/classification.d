/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
/// Pure domain services: the security-domain rules of the platform.
module neko.platform.domain.services.policies.classification;

import std.digest : toHexString, LetterCase;
import std.digest.sha : sha256Of;
import neko.platform.domain.entities;
import neko.platform.domain.enumerations;
import neko.platform.domain.exceptions;

@safe:

/// Which services a platform instance may host.
struct ClassificationPolicy {
  SecurityDomain platformDomain;

  /// A platform must never host data classified above its own domain.
  void requireHostable(SecurityDomain classification) const {
    if (classification > platformDomain)
      throw new PolicyViolationException("A " ~ platformDomain.label ~ " platform cannot host "
          ~ classification.label ~ " services");
  }
}
unittest {
  auto hosting = ClassificationPolicy(SecurityDomain.restricted);
  hosting.requireHostable(SecurityDomain.open);
  bool refused;
  try
    hosting.requireHostable(SecurityDomain.secret);
  catch (PolicyViolationException)
    refused = true;
  assert(refused);
}