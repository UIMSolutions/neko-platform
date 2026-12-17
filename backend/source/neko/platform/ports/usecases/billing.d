/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
/// Driving ports: what presentation adapters (REST, OData, CLI, web) may call.
/// Implementations throw PlatformException subclasses on business errors.
module neko.platform.ports.usecases.billing;

import neko.platform.application.dtos;
import neko.platform.domain.entities.iprule : NetworkDecision, RequestArea;
import neko.platform.domain.entities.landscape : Landscape, ServicePlan;
import neko.platform.domain.entities.rolecollection : RoleCollection;

@safe:

/// Billing use case interface for retrieving bills and CSV exports.
interface IBillingUseCase {
  /// "" = the current month.
  BillDto bill(string month = "");
  
  /// The bill as CSV (one line per subaccount and plan).
  string csv(string month = "");
}
