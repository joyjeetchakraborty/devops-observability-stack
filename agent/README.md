# Agent mode: monitoring remote hosts (v1)

This folder holds the original v1 setup of this repository. Use it on servers you want to monitor from a **central** Prometheus, Grafana and Loki server. It runs the exporters only; the backend runs elsewhere.

For a self-contained stack with Prometheus and Grafana included, use the [main setup](../README.md) instead.

| Service | Port | Purpose |
|---|---|---|
| Node Exporter | 9100 | Host metrics |
| cAdvisor | 8181 | Container metrics |
| Nginx Prometheus Exporter | 9113 | Nginx `stub_status` metrics |
| Apache Exporter (commented out) | 9117 | Apache `server-status` metrics |
| Promtail | 9080 | Ships `/var/log` to Loki |

> **Note:** these ports are published on all interfaces so the central Prometheus can scrape them. Restrict them with a firewall or security group to the monitoring server's IP. Promtail is deprecated in favour of Grafana Alloy; this setup keeps Promtail for compatibility with existing v1 installs.

## Setup

```bash
git clone https://github.com/joyjeetchakraborty/devops-observability-stack.git
cd devops-observability-stack/agent
```

### Nginx status endpoint

Edit `nginx_conf.d_server-status.conf` first and replace `<docker network subnet>` with the exporter's Docker network subnet (`docker network inspect <network>` shows it).

```bash
sudo cp nginx_conf.d_server-status.conf /etc/nginx/conf.d/server-status.conf
sudo nginx -t && sudo systemctl reload nginx
curl http://localhost/status        # verify
```

### Apache status endpoint (optional)

```bash
sudo cp apache2_conf-available_server-status.conf /etc/apache2/conf-available/server-status.conf
sudo a2enmod status && sudo a2enconf server-status
sudo systemctl restart apache2
curl "http://localhost/server-status?auto"   # verify
```

Then uncomment the `apache_exporter` service in `docker-compose.yml`.

### Promtail

```bash
sudo mkdir -p /etc/promtail
sudo cp promtail-config.yml /etc/promtail/
sudo touch /etc/promtail/positions.yml
sudo chmod 666 /etc/promtail/positions.yml
```

Edit `/etc/promtail/promtail-config.yml` and replace `<SERVER_IP>` with your Loki server's address.

### Start the exporters

```bash
cp sample.env .env
nano .env
docker compose up -d
docker ps                           # verify
```

On the central Prometheus server, add a scrape job for each exporter port on this host.

## Screenshots (v1)

| Grafana infrastructure dashboard | Prometheus targets | Node Exporter aggregation |
|---|---|---|
| ![Grafana Dashboard](screenshots/Grafana-Dashboard.png) | ![Prometheus Targets](screenshots/Prometheus-Targets.png) | ![Node Exporter](screenshots/Node-Exporter.png) |

![v1 architecture](screenshots/observability-architecture.png)
