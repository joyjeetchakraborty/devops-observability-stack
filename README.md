# DevOps Observability Stack

**A one-command Docker monitoring stack: Prometheus, cAdvisor, Node Exporter and a professional Grafana dashboard, with tested alert rules, Alertmanager notifications (email, Slack, webhook) and an optional public read-only mode over HTTPS.**

[![Validate](https://github.com/joyjeetchakraborty/devops-observability-stack/actions/workflows/validate.yml/badge.svg)](https://github.com/joyjeetchakraborty/devops-observability-stack/actions/workflows/validate.yml)
![Docker Compose](https://img.shields.io/badge/Docker%20Compose-v2-2496ED?logo=docker&logoColor=white)
![Prometheus](https://img.shields.io/badge/Prometheus-v3.16-E6522C?logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-13.3-F46800?logo=grafana&logoColor=white)
![Alertmanager](https://img.shields.io/badge/Alertmanager-v0.35-E6522C?logo=prometheus&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-green)

![Docker Infrastructure Monitoring dashboard](screenshots/dashboard-full.png)

## Contents

- [Overview](#overview)
- [Technology stack](#technology-stack)
- [Architecture](#architecture)
- [Quick start](#quick-start)
- [Public read-only mode](#public-read-only-mode)
- [The dashboard](#the-dashboard)
- [Alerting](#alerting)
- [Metrics explained](#metrics-explained)
- [Security](#security)
- [Operating the stack](#operating-the-stack)
- [Deploying to AWS](#deploying-to-aws)
- [Monitoring other hosts (agent mode)](#monitoring-other-hosts-agent-mode)
- [Repository layout](#repository-layout)
- [What this project demonstrates](#what-this-project-demonstrates)

## Overview

This project runs a complete container-monitoring environment on any Linux host with Docker. One command starts:

- **Prometheus** to collect and store metrics and evaluate alert rules
- **cAdvisor** for per-container CPU, memory and network metrics
- **Node Exporter** for host CPU, memory, disk and load
- **Grafana** with a provisioned, dark-themed dashboard built for operations teams and technical leadership
- **Alertmanager** to group, de-duplicate and route alerts to email, Slack or any webhook
- **Four demo workloads** (Nginx, Redis, a Python API and a load generator) so the dashboard shows real, moving data from the first minute

Everything is configuration as code: the data source, dashboard and alert rules live in files, images are version-pinned, and nothing needs clicking in the Grafana UI.

An optional **public mode** puts Caddy in front of Grafana for automatic HTTPS and gives visitors anonymous, read-only access to the dashboard, with login, admin and query-exploration pages blocked at the proxy.

## Technology stack

| Component | Version | Purpose |
|---|---|---|
| Docker Engine + Compose v2 | 24+ | Container runtime and orchestration |
| Prometheus | v3.16.0 | Metrics collection and storage (15-day retention) |
| cAdvisor | v0.61.1 | Container performance metrics |
| Node Exporter | v1.13.1 | Host-level metrics |
| Grafana | 13.3.2 | Dashboards and visualisation |
| Alertmanager | v0.35.1 | Alert grouping, inhibition and notifications |
| Caddy | 2.11.9 | Reverse proxy with automatic HTTPS (public mode) |
| Nginx, Redis, Python | 1.29.8, 8.12.0, 3.13.18 | Demo workloads |
| GitHub Actions | | Config validation, alert-rule unit tests and an end-to-end smoke test on every PR |

## Architecture

```mermaid
flowchart LR
    visitor([Visitor]) -- "HTTPS :443" --> caddy["Caddy<br/>TLS + path blocking"]
    admin([Admin]) -- "127.0.0.1:3000<br/>or SSH tunnel" --> grafana
    caddy -- "read-only Viewer" --> grafana["Grafana<br/>provisioned dashboard"]
    grafana -- PromQL --> prometheus[("Prometheus<br/>15-day TSDB")]
    prometheus -- "scrape every 15s" --> cadvisor[cAdvisor]
    prometheus -- "scrape every 15s" --> node[Node Exporter]
    prometheus -- "firing alerts" --> alertmanager["Alertmanager<br/>group + inhibit"]
    alertmanager -- "opt-in" --> notify([Email / Slack / Webhook])
    cadvisor -. "reads cgroups" .-> engine[[Docker Engine]]
    node -. "reads /proc, /sys" .-> host[[Linux host]]
    engine --- demo

    subgraph demo [Demo workloads]
        nginx[demo-nginx]
        redis[demo-redis]
        api[demo-api]
        loadgen[demo-loadgen]
    end
```

**Network design**

- Two Docker networks: `monitoring` (Prometheus, Alertmanager, Grafana, cAdvisor, Node Exporter, Caddy) and `demo` (the workloads). The workloads can't reach the monitoring services.
- **Prometheus, Alertmanager and Grafana bind to `127.0.0.1` only.** cAdvisor and Node Exporter have no host ports at all; only Prometheus reaches them over the internal network.
- In public mode, **Caddy is the only service exposed to the internet** (ports 80 and 443).

## Quick start

**Prerequisites:** a Linux host (Ubuntu 22.04+ recommended) with Docker Engine 24+ and the Compose v2 plugin, about 1 GB of free RAM and 2 GB of disk.

```bash
git clone https://github.com/joyjeetchakraborty/devops-observability-stack.git
cd devops-observability-stack

cp .env.example .env
nano .env                     # set GRAFANA_ADMIN_PASSWORD

docker compose up -d --build
docker compose ps             # every service with a health check shows (healthy)
```

Then open:

| URL | What you'll see |
|---|---|
| http://localhost:3000 | Grafana: the dashboard is the home page (log in with your `.env` credentials) |
| http://localhost:9090/targets | Prometheus: `prometheus`, `cadvisor`, `node-exporter` and `alertmanager` all **UP** |
| http://localhost:9090/alerts | The 8 alert rules, all green (inactive) |
| http://localhost:9093 | Alertmanager: active alerts and silences |

The dashboard fills with data within a minute. On a remote server, reach them through an SSH tunnel:

```bash
ssh -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 -L 9093:127.0.0.1:9093 user@your-server
```

## Public read-only mode

To share the dashboard publicly (for example, from a portfolio or LinkedIn), add the public override file:

```bash
# in .env
DOMAIN=monitor.example.com    # a DNS A record pointing at this host

docker compose -f compose.yaml -f compose.public.yaml up -d
```

What changes:

- **Caddy** obtains and renews a free Let's Encrypt certificate for `DOMAIN` and redirects HTTP to HTTPS.
- **Anonymous visitors get the Viewer role**: they can view the dashboard, change the time range and filter containers, but can't edit, save, sign up or see the Grafana version.
- **Blocked at the proxy (HTTP 403):** `/login`, `/admin`, `/profile`, `/explore`, `/connections`, `/alerting`, `/a/*` (app plugins) and the admin, service-account and API-key APIs.
- **Administration** happens only on the host at `http://127.0.0.1:3000`, over an SSH tunnel.
- Security headers (HSTS, `X-Frame-Options: DENY`, `nosniff`, a strict referrer policy) are added, and the `Server` header is removed.

For a local test, use `DOMAIN=localhost`. Caddy then issues a certificate from its own local authority, so the browser shows a certificate warning, which is expected.

The trade-offs of this approach are covered under [Security](#security) and in [ADR 0001](docs/adr/0001-public-read-only-access.md).

## The dashboard

**Docker Infrastructure Monitoring** is provisioned automatically from [`grafana/dashboards/docker-monitoring.json`](grafana/dashboards/docker-monitoring.json) and is read-only in the UI, so the file in Git stays the single source of truth.

| Section | Panels |
|---|---|
| **Executive Infrastructure Overview** | Containers, Running, Stopped, Availability %, container CPU, memory and network; host uptime; UP/DOWN status of each monitoring component; host CPU, memory and root-disk gauges; load per core |
| **Active Alerts** | Count of firing alerts, and a table of firing and pending alerts with severity and the affected container or host |
| **Container Performance** | A table with status, CPU %, memory, memory % of limit, network receive/transmit and uptime for every container |
| **Historical Performance** | CPU, memory and network over time per container; host CPU and memory with threshold lines; current CPU and memory comparisons |

- **Container filter** at the top (multi-select, defaults to All)
- **Time ranges:** last 15 minutes, 1 hour, 6 hours, 24 hours and 7 days; auto-refresh every 30 seconds
- All queries aggregate by container **name**, so a restarted or recreated container stays one continuous line

| Executive overview | Container details | Historical performance |
|---|---|---|
| ![Overview](screenshots/dashboard-overview.png) | ![Containers](screenshots/dashboard-containers.png) | ![History](screenshots/dashboard-history.png) |

### Health thresholds

| Metric | Healthy | Warning | Critical |
|---|---|---|---|
| CPU (container share of host, host CPU) | < 70% | 70–90% | ≥ 90% |
| Memory (host, container % of limit) | < 70–75% | 70/75–90% | ≥ 90% |
| Root disk | < 75% | 75–90% | ≥ 90% |
| Load per core | < 70% | 70–100% | ≥ 100% |
| Availability | 100% | 90–99% | < 90% |
| Monitoring targets | UP | | DOWN |

Thresholds live in each panel's `thresholds` block in the dashboard JSON. Change the values there and Grafana reloads the file within 10 seconds.

## Alerting

Prometheus evaluates the rules in [`prometheus/rules/alerts.yml`](prometheus/rules/alerts.yml) every 15 seconds and sends firing alerts to **Alertmanager**, which groups them, suppresses noise and sends notifications. The same alerts appear on the dashboard's **Active Alerts** row, so they're visible even with no notification channel set up.

![Active Alerts row while a container is down](screenshots/dashboard-alerts.png)

### Alert rules

Thresholds match the dashboard's red line, and every rule has a `for:` window so a short spike doesn't page anyone.

| Alert | Fires when | For | Severity |
|---|---|---|---|
| `ContainerDown` | A container seen in the last hour hasn't been seen for 60 s (same logic as the **Stopped** stat) | 1m | critical |
| `ContainerHighCPU` | CPU above 90% of the container's **own CPU limit** | 5m | warning |
| `ContainerMemoryNearLimit` | Working set above 90% of the memory limit (OOM risk) | 5m | warning |
| `HostHighCPU` | Host CPU above 90% | 10m | warning |
| `HostMemoryHigh` | Host memory above 90% | 5m | warning |
| `HostDiskSpaceLow` | Root disk above 90% | 10m | warning |
| `HostDiskSpaceCritical` | Root disk above 95% | 5m | critical |
| `TargetDown` | Prometheus can't scrape a target | 1m | critical |

**Pending vs firing.** When a condition first becomes true the alert is *pending* (amber on the dashboard). Only if it stays true for the whole `for:` window does it *fire* (red) and reach Alertmanager.

### Keeping the noise down

- **Grouping:** alerts are grouped by alert name and container/instance; the first notification waits 30 s to collect related alerts, and a still-firing alert is repeated every 4 hours.
- **Inhibition:** `HostDiskSpaceCritical` hides `HostDiskSpaceLow` for the same disk, and if **cAdvisor itself is down**, the resulting flood of `ContainerDown` alerts is suppressed so only the cause, `TargetDown`, is reported.
- **Resolved notifications** are sent when an alert clears.

### Turning on notifications

Notifications are **opt-in**: fill in a channel in `.env` and recreate Alertmanager. Leave a channel empty to keep it off. You can enable several at once.

| Channel | Settings in `.env` |
|---|---|
| Email | `ALERT_EMAIL_TO`, `SMTP_SMARTHOST`, `SMTP_FROM`, `SMTP_USERNAME`, `SMTP_PASSWORD` |
| Slack | `SLACK_WEBHOOK_URL` (an [incoming webhook](https://api.slack.com/messaging/webhooks)), optional `SLACK_CHANNEL` |
| Webhook | `ALERT_WEBHOOK_URL`: receives Alertmanager's JSON (n8n, a ticketing system, Teams via a connector, ...) |

```bash
docker compose up -d alertmanager
docker compose logs alertmanager | grep render-config   # lists the channels that are on
```

**Gmail:** use `SMTP_SMARTHOST=smtp.gmail.com:587` and an [app password](https://support.google.com/accounts/answer/185833) (needs 2-Step Verification), not your normal password.

Alertmanager can't read environment variables itself, so [`alertmanager/render-config.sh`](alertmanager/render-config.sh) builds its config from `.env` each time the container starts. Secrets never touch the repository. See [ADR 0003](docs/adr/0003-alerting-with-alertmanager.md).

### Try it

```bash
docker compose stop demo-redis    # ContainerDown: pending after ~1 min, firing ~1 min later
docker compose start demo-redis   # resolves within a couple of minutes
```

Watch it at http://localhost:9090/alerts, http://localhost:9093 and on the dashboard. To mute an alert during maintenance, create a **silence** in the Alertmanager UI.

### Tested rules

[`prometheus/tests/alerts.test.yml`](prometheus/tests/alerts.test.yml) unit-tests every rule with `promtool`, including that a CPU spike shorter than the `for:` window stays pending and never fires. CI also stops `demo-redis` on every pull request and fails unless `ContainerDown` reaches Alertmanager.

```bash
docker run --rm -v "$PWD/prometheus:/etc/prometheus:ro" --entrypoint promtool \
  prom/prometheus:v3.16.0 test rules /etc/prometheus/tests/alerts.test.yml
```

## Metrics explained

| Panel | PromQL (simplified) | Notes |
|---|---|---|
| Running | `count(time() - container_last_seen < 60)` | Containers reported by cAdvisor in the last 60 s |
| Stopped | seen in the last hour but not in the last 60 s | cAdvisor stops reporting a container once it stops |
| Container CPU % | `rate(container_cpu_usage_seconds_total[5m]) * 100` | Per container: % of one core. KPI: share of total host CPU |
| Memory | `container_memory_working_set_bytes` | Working set, which is what the kernel uses for OOM decisions |
| Memory % of limit | working set ÷ `container_spec_memory_limit_bytes` | Every service has a memory limit in `compose.yaml` |
| Network | `rate(container_network_{receive,transmit}_bytes_total[5m])` | Receive is drawn above zero, transmit below |
| Uptime | `time() - container_start_time_seconds` | Resets when a container restarts |
| Host CPU | `1 - avg(rate(node_cpu_seconds_total{mode="idle"}[5m]))` | From Node Exporter |
| Host memory | `1 - MemAvailable / MemTotal` | Excludes reclaimable cache |
| Monitoring status | `up` | 1 = Prometheus scraped the target successfully |

**Known limits:** cAdvisor doesn't expose a container restart counter, so the dashboard shows uptime instead. Docker health-check status isn't exported by cAdvisor either; adding a Docker-events exporter would cover both.

## Security

- **No secrets in Git.** `.env` is ignored, and `.env.example` holds placeholders only. Compose refuses to start Grafana without `GRAFANA_ADMIN_PASSWORD`. Notification credentials go only into `.env`; the Alertmanager config is generated inside the container at start.
- **Minimal exposure.** Prometheus, Alertmanager and Grafana listen on localhost only; cAdvisor and Node Exporter have no host ports. In public mode, only Caddy (80/443) is exposed. Public visitors see alert names on the dashboard, but never Alertmanager, its silences or notification settings.
- **Read-only public access.** Anonymous Viewer role, sign-up disabled, basic auth disabled, version hidden, embedding blocked, secure cookies.
- **Admin pages unreachable from the internet.** Caddy blocks login, admin and exploration paths, and the dashboard is read-only even for the admin.
- **Resource limits** on every container, so a runaway workload can't starve the host.
- **Pinned images** for reproducible, reviewable upgrades.

**Limitations to be aware of:**

1. **Anonymous Viewers can run their own PromQL queries** through Grafana's data-source query API (`/api/ds/query`), which the dashboard itself needs. With demo metrics that's harmless, but **don't use public mode on a host whose metrics are sensitive.**
2. **cAdvisor runs privileged** and Node Exporter reads the host filesystem read-only. That's standard for these tools, but both are kept off every public network.
3. **No rate limiting.** For a long-running public demo, put Cloudflare or AWS WAF in front of the host.
4. **Notification secrets are visible to anyone with Docker access on the host** (for example through `docker inspect alertmanager`). Treat Docker access as root access, as usual.
5. Grafana's built-in "share externally" link would avoid point 1, but it doesn't support template variables such as the container filter. See [ADR 0001](docs/adr/0001-public-read-only-access.md).

## Operating the stack

| Task | Command |
|---|---|
| Start | `docker compose up -d --build` |
| Start with public mode | `docker compose -f compose.yaml -f compose.public.yaml up -d` |
| Status | `docker compose ps` |
| Logs | `docker compose logs -f grafana` (or any service) |
| Restart one service | `docker compose restart prometheus` |
| Apply new notification settings | `docker compose up -d alertmanager` |
| Silence an alert | Alertmanager UI at http://localhost:9093 → **New Silence** |
| Test the alert pipeline | `docker compose stop demo-redis`, then `start` it again |
| Stop (keep data) | `docker compose down` |
| Remove everything, including data | `docker compose down -v` |
| More or less demo load | set `DEMO_API_WORK` / `DEMO_LOAD_INTERVAL` in `.env`, then `docker compose up -d demo-loadgen` |
| Upgrade an image | change its tag in `compose.yaml`, then `docker compose up -d` |

In public mode, add `-f compose.yaml -f compose.public.yaml` to each command.

**Persistence and reboots.** Prometheus, Alertmanager and Grafana data live in named volumes (`prometheus_data`, `alertmanager_data` for silences, `grafana_data`) and survive restarts. Every service uses `restart: unless-stopped`, so the stack comes back after a host reboot as long as Docker starts at boot (`sudo systemctl enable docker`).

Having problems? See [docs/troubleshooting.md](docs/troubleshooting.md).

## Deploying to AWS

The stack runs on a single small instance. [docs/aws-deployment.md](docs/aws-deployment.md) walks through it step by step: instance choice, security group, firewall, DNS, HTTPS and an estimated monthly cost (roughly **US$12–18 a month**, depending on region and instance).

## Monitoring other hosts (agent mode)

The [`agent/`](agent/) folder contains the original v1 setup: Node Exporter, cAdvisor, an Nginx exporter and Promtail, for servers you want to monitor from a central Prometheus/Grafana/Loki server. See [agent/README.md](agent/README.md).

## Repository layout

```
.
├── compose.yaml                  # monitoring stack + demo workloads
├── compose.public.yaml           # optional: Caddy HTTPS + anonymous read-only access
├── .env.example                  # settings template (copy to .env)
├── prometheus/
│   ├── prometheus.yml            # scrape targets, rule files, Alertmanager
│   ├── rules/alerts.yml          # alert rules
│   └── tests/alerts.test.yml     # promtool unit tests for the rules
├── alertmanager/render-config.sh # builds the Alertmanager config from .env
├── grafana/
│   ├── provisioning/             # data source and dashboard providers
│   └── dashboards/               # docker-monitoring.json
├── caddy/Caddyfile               # reverse proxy, HTTPS, blocked paths, headers
├── demo/app/                     # demo Python API (Dockerfile + app.py)
├── agent/                        # v1: exporters for remote hosts
├── docs/                         # AWS guide, troubleshooting, ADRs
├── screenshots/
└── .github/workflows/validate.yml
```

## What this project demonstrates

- Designing a container observability stack with Prometheus, cAdvisor, Node Exporter and Grafana
- Writing PromQL that stays correct through container restarts (aggregating by name, not ID)
- Grafana dashboards and data sources as code, using provisioning
- Secure-by-default networking: localhost binding, no unnecessary ports, network separation
- Exposing a dashboard publicly and safely with Caddy, automatic TLS and least-privilege access
- Reproducible deployments: pinned images, health checks, resource limits, persistent volumes
- Alerting that is actionable rather than noisy: `for:` windows, grouping, inhibition and opt-in notification channels
- Alert rules treated as code, with unit tests and an end-to-end alert test in CI
- CI that validates every config file and runs the full stack in a smoke test
- Documenting trade-offs openly (see `docs/adr/`)

## License

[MIT](LICENSE) © Joyjeet Chakraborty

⭐ If you find this useful, please consider starring the repository.
