# ADR 0001: Public read-only access with anonymous Viewer and Caddy

**Status:** Accepted, November 2026

## Context

The dashboard must be shareable through a public URL (LinkedIn, a portfolio site) without visitors logging in, editing anything or reaching Grafana's admin functions. Prometheus and cAdvisor must never be public, and the connection must use HTTPS.

## Options considered

1. **Grafana "share externally" (public dashboard) link.** Grafana serves one dashboard through a special URL and runs only that dashboard's saved queries, so visitors can't send their own queries.
   *Rejected:* externally shared dashboards don't support template variables, so the container filter, a core requirement, wouldn't work.
2. **Anonymous access with the Viewer role behind a reverse proxy.** Visitors are treated as Viewers of the main organisation, and the proxy blocks login, admin and exploration paths.
3. **Static snapshots** published on a schedule. *Rejected:* not live, and snapshots expose data without the interactivity that makes the demo useful.

## Decision

Use **option 2**, isolated in an opt-in override file (`compose.public.yaml`) so the default stack stays local-only.

- Grafana: anonymous access as Viewer; sign-up, basic auth, embedding and Gravatar disabled; version hidden; secure cookies; the dashboard is read-only even for admins (provisioned from Git).
- Caddy: automatic Let's Encrypt TLS, HTTP→HTTPS redirect, security headers, and HTTP 403 for `/login`, `/admin`, `/profile`, `/explore`, `/connections`, `/alerting`, `/a/*` and the admin, service-account and API-key APIs.
- Administration: only via `127.0.0.1:3000` on the host, over an SSH tunnel.

## Consequences

- ✅ Visitors get the full interactive dashboard, including the container filter and time ranges.
- ✅ No credentials are shared, and the admin login isn't reachable from the internet.
- ⚠️ Viewers can still send arbitrary PromQL through `/api/ds/query`, which the dashboard needs. This is acceptable only because the metrics are non-sensitive demo data. **Don't use this mode for production metrics.**
- ⚠️ No rate limiting. A long-running public demo should sit behind Cloudflare or AWS WAF.
- If Grafana adds template-variable support to externally shared dashboards, option 1 becomes the better choice.
