# One-way transfer consolidation

Source reviewed at [vibe-technology-plattform febc990](https://github.com/UIMSolutions/vibe-technology-plattform/tree/febc9901b5748b9fde4933985d2691b5d3dd9a60).
The platform owns cross-domain policy. Integration and Edge keep their existing
scope boundaries. No new dependency on the prototype is required.

| Prototype | Destination and decision |
| --- | --- |
| domain/domain.d | SecurityDomain.canExportTo and canImportFrom share one strict upward relation. Direct open to secret remains possible. |
| domain/transfer.d | Use Foundation-backed TransferId. ChannelManifest and TransferRoute constrain channel IDs, tenants, media type, size, expiry and classification. |
| application and ports | Keep TransferPackagesUseCase, repository, clock, event publisher and existing replay checks. Channel verification and scanning remain separate prerequisites. |
| adapters/filedrop_* | Development only. Do not copy the unbounded reads or archive moves into a trusted receiver. |
| app.d and dub.sdl | Retain open, restricted, confidential and secret builds. Runtime policy checks do not prove removal of code from binaries. |
| client | Keep the platform cockpit and transfer views. No mock login, mock data or duplicate management API is deployed. |

Map names explicitly during migration (offen to open, vsNfd to restricted,
geheim to secret). Never copy numeric ordinals. Prototype value 2 means
geheim while platform value 2 means confidential. Do not feed prototype
documents to the v1 parser or infer a security approval from these names.

## Channel boundary

Select a route from trusted local channel configuration. Without a matching
route deny the transfer. Bound the input before reading it, verify origin and
manifest binding to payload, decrypt with size limits, then call
TransferRoute.requireInbound with the local domain, verified manifest,
measured plaintext length and trusted Unix time. A successful call yields
the destination classification because the input label cannot exceed the
source and the destination is strictly higher. Reject empty content and
expiry at the current second. Scan content before storage, enforce durable
replay protection and record local audit events without a return channel.

This is a policy API, with no live file-drop endpoint. The existing
neko-transfer/1 checksum is unkeyed and provides no sender authentication.
Its schema lacks verified tenant, label, content type and expiry fields.
Do not synthesize them from request headers. A versioned authenticated
envelope, scanner, key management, persistent quarantine and deployment
checks are required before enabling a prototype channel.
