# ADR 0003: Prometheus alert rules with Alertmanager, configured from .env

**Status:** Accepted, December 2026

## Context

The dashboard showed problems but told no one about them. The stack needs alerts for the failures that matter (a container going down, a container running out of CPU or memory headroom, host resources, scrape failures), with notifications by email, Slack or webhook, without putting credentials in Git and without making a fresh clone harder to start.

## Options considered

1. **Grafana-managed alerting:** rules and contact points in Grafana. Works, but ties alerting to the dashboard tool, is harder to unit-test, and the rules would live in Grafana's provisioning format rather than plain PromQL.
2. **Prometheus rules + Alertmanager:** the standard Prometheus pattern. Rules are plain YAML, testable with `promtool test rules`, and portable to any Prometheus.
3. For Alertmanager's credentials:
   - a committed `alertmanager.yml` with placeholders the user edits (easy to leak secrets by committing them);
   - Alertmanager's `*_file` options (covers passwords and URLs, but not addresses, hosts or which channels are on);
   - **generating the config from environment variables at container start.**

## Decision

Use **Prometheus alert rules with Alertmanager v0.35.1**. A small POSIX shell script, `alertmanager/render-config.sh`, runs as the container's entrypoint, writes the config to `/tmp` from `.env` values and then starts Alertmanager. Each channel (email, Slack, webhook) is added only when its variables are set, so a fresh clone starts with no notifications and nothing to configure.

Thresholds match the dashboard's red line (90%) and every rule has a `for:` window. `ContainerDown` reuses the dashboard's "Stopped" logic so the alert and the panel always agree. CPU and memory alerts compare against each container's **own limit**, not the host.

The dashboard shows alerts from Prometheus's `ALERTS` series. An Alertmanager data source is **not** provisioned in Grafana, because in public mode anonymous Viewers could then read Alertmanager's API (silences, receiver settings) through Grafana's data-source proxy.

## Consequences

- ✅ Rules are code: reviewed in PRs, unit-tested, and checked end to end in CI by stopping a container and waiting for the alert.
- ✅ No credentials in the repository, and `git clone` + `docker compose up` still works with zero setup.
- ✅ Noise controls are explicit: `for:` windows, grouping, a 4-hour repeat, and inhibition (cAdvisor down hides the resulting `ContainerDown` flood; critical disk hides the disk warning).
- ⚠️ Changing notification settings needs `docker compose up -d alertmanager` (not `restart`), because Compose reads `.env` only when it creates the container.
- ⚠️ Secrets are visible to anyone with Docker access on the host through `docker inspect`.
- ⚠️ `ContainerDown` relies on the one-hour look-back: a container stopped for more than an hour stops alerting and drops off the dashboard. Long-lived tracking of expected services would need explicit per-service rules.
- ⚠️ Silences and alert management live in the Alertmanager UI on localhost, not in Grafana.
