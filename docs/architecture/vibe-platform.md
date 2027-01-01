# Cloud Foundry probes from vibe-platform

[Source snapshot](https://github.com/UIMSolutions/vibe-platform/tree/ad4f2cd8cfb82a2e6b7feefe946ab3af9c1811c4)
(Apache-2.0). The service example contributes two GET probes to the existing
Neko HTTP controller. No additional listener or DUB dependency is needed.

| Path | Expected response after access checks |
| --- | --- |
| /health | Existing plain text including the domain label. The MTA keeps this check. |
| /health/live | HTTP 200, JSON with check=liveness and status=UP. |
| /health/ready | HTTP 200 with UP and ready=true, or HTTP 503 with DOWN and ready=false. |

The process reads READINESS at startup. An absent value enables readiness.
Only true, 1, yes and on (case insensitive) enable it when explicitly set.
This switch signals whether a load balancer should send traffic. It does
not enforce admission or test the availability of registered services.
Both JSON paths retain the normal firewall and account resolution chain.
Use an authorized probe source and a valid account host. No public path
prefix is exempted. Keep the existing Cloud Foundry health check when
withdrawing traffic to avoid restarting a live instance.

## Smoke test

Run an open development instance with a valid local account and default TCP
port. From an allowed host, check the following before and after restarting
with READINESS=false. Expect 200/200/200 and then 200/200/503 respectively.

```sh
for path in health health/live health/ready; do
  curl -sS -w ' HTTP %{http_code}\n' "http://127.0.0.1:8080/$path"
done
```

## Ownership

- Keep PORT handling, the cockpit at / and the deployment descriptor in
  Neko Platform. Omit the demo greeting, version, SHA and timestamps from
  probes. Clients parsing the old JSON /health must switch to the new paths.
- The root uim-platform manifest names missing subpackages. The only root
  D module declares a name. There are no implementations there to move to
  UIM Foundation, Framework, Domains or Neko Services.
- Keep the original demonstration binary, Docker files and GHCR publishing
  workflow out of the platform build. This migration does not publish an image.
