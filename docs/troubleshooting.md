# Troubleshooting

Start with these three commands; they answer most questions:

```bash
docker compose ps                         # which service is unhealthy or restarting?
docker compose logs --tail 50 <service>   # why?
curl -s localhost:9090/api/v1/targets | grep -o '"health":"[a-z]*"'   # are scrapes working?
```

## Grafana won't start: "Set GRAFANA_ADMIN_PASSWORD in .env"

You haven't created `.env`, or the password line is empty.

```bash
cp .env.example .env && nano .env
```

## A Prometheus target is DOWN

Open http://localhost:9090/targets and read the error next to the target.

- **`connection refused` or `no such host`:** the exporter isn't running. Check `docker compose ps` and `docker compose logs cadvisor` (or `node-exporter`).
- **Context deadline exceeded:** the host is overloaded; check the Host CPU gauge.

## Dashboard panels show "No data"

1. Is Prometheus scraping? Every target at `/targets` should be **UP**.
2. Wait about a minute after a fresh start: rate-based panels need at least two scrapes.
3. Is the **Container** filter set to containers that exist? Reset it to **All**.
4. Test the data source: **Connections → Data sources → Prometheus → Save & test**.

## An alert stays pending or never fires

1. Check the rule at http://localhost:9090/alerts. **Pending** means the condition is true but its `for:` window (1–10 minutes) hasn't passed yet; that's working as designed.
2. Not even pending? Run the rule's expression on the **Graph** page at http://localhost:9090. No result means the condition isn't true or the metric is missing (for example, `ContainerHighCPU` only covers containers with a CPU limit).
3. Rules loaded at all? `curl -s localhost:9090/api/v1/rules | jq '.data.groups[].name'` should list `containers`, `host` and `monitoring`. If not, `docker compose logs prometheus` shows the rule-file error.

## The alert fires but no notification arrives

1. See which channels are on: `docker compose logs alertmanager | grep render-config`. If it says `none`, the `.env` values didn't reach the container; run `docker compose up -d alertmanager` after editing `.env` (a plain `restart` doesn't re-read `.env`).
2. Read the delivery error: `docker compose logs alertmanager | grep -i notify`.
3. **Gmail:** `535 Username and Password not accepted` means you used your normal password. Create an app password (needs 2-Step Verification) and use `smtp.gmail.com:587`.
4. **A `$` in a password** is read by Compose as a variable. Write it as `$$` in `.env`.
5. Is the alert silenced or inhibited? The Alertmanager UI shows silences, and `TargetDown` for cAdvisor deliberately hides `ContainerDown`.
6. The first notification waits about 30 seconds (`group_wait`) to group related alerts.

## Alertmanager keeps restarting

`docker compose logs alertmanager` shows the reason:

- **`render-config.sh: not found` or `$'\r'`:** the script has Windows line endings. Fix with `sed -i 's/\r$//' alertmanager/render-config.sh`.
- **A config error from Alertmanager:** usually an odd character in a `.env` value. Check that each URL starts with `https://` (or `http://`) and that `SMTP_SMARTHOST` is `host:port`.

## Every container shows ContainerDown at once

cAdvisor itself is down, so no container is being seen. Only `TargetDown` (job `cadvisor`) is notified; the `ContainerDown` alerts are inhibited. Fix cAdvisor (see [A Prometheus target is DOWN](#a-prometheus-target-is-down)) and they clear.

## cAdvisor or Node Exporter fails on Docker Desktop (macOS / Windows)

These exporters read the host's `/sys`, `/proc` and the Docker data directory, which Docker Desktop hides inside its VM. Typical errors mention `rslave`, `/dev/kmsg` or `/dev/disk`.

The stack is designed for a Linux host. On Docker Desktop, remove the `devices:` block and the `/dev/disk` volume from `cadvisor`, and change `/:/host:ro,rslave` to `/:/host:ro` for `node-exporter`. Host metrics will then describe Docker Desktop's VM, not your laptop.

## Caddy shows (unhealthy) or the site doesn't load

```bash
docker logs caddy --tail 30
```

- **ACME / certificate errors:** the DNS A record doesn't point at this host yet, or ports 80/443 are blocked by the security group or firewall. Check `dig +short $DOMAIN`.
- **`address already in use`:** something else (often a host Nginx or Apache) is listening on 80 or 443. Stop it or move it.
- **Certificate warning with `DOMAIN=localhost`:** expected. Caddy uses its own local certificate authority for localhost.

## I changed the Dockerfile but nothing changed

Compose recreates a container only when its configuration changes, and the image name stays `observability-demo-api:1.0`. Force it:

```bash
docker compose up -d --build --force-recreate demo-api
```

Or bump the tag in `compose.yaml` (for example to `1.0.1`).

## Dashboard edits disappear

That's by design: the dashboard is provisioned from `grafana/dashboards/docker-monitoring.json` and is read-only in the UI. To change it, edit the JSON (or copy the dashboard with **Save as**, edit the copy, export its JSON and replace the file). Grafana reloads the file within 10 seconds.

## The stack doesn't come back after a reboot

Make sure Docker starts at boot:

```bash
sudo systemctl enable docker
```

Every service already has `restart: unless-stopped`. A service you stopped manually with `docker compose stop` stays stopped until you start it again.

## Disk is filling up

- Prometheus keeps 15 days of data. Lower `PROMETHEUS_RETENTION` in `.env` (for example `7d`), then `docker compose up -d prometheus`.
- Container logs are capped at 3 × 10 MB per service.
- Clean unused images: `docker image prune`.

## Start completely fresh

```bash
docker compose down -v     # removes containers AND the Prometheus/Grafana data volumes
docker compose up -d --build
```
