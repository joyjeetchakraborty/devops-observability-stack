# Deploying to AWS EC2

This guide puts the stack on a single EC2 instance in public read-only mode. It's a demonstration environment, so it's sized and configured for low cost, not high availability.

## 1. Choose an instance

The full stack (Prometheus, Grafana, cAdvisor, Node Exporter, Caddy and the four demo workloads) uses about 0.5 GB of RAM and a few percent of CPU at rest.

| Option | vCPU / RAM | Notes |
|---|---|---|
| **t4g.small** (recommended) | 2 / 2 GB, Arm | Cheapest comfortable fit. All images in this repo are multi-arch. |
| t3.small | 2 / 2 GB, x86 | Use if you need x86. |
| Lightsail 2 GB bundle | 2 / 2 GB | Simplest billing: instance, IPv4 and transfer in one price. |

Avoid 1 GB instances: Grafana and Prometheus will run, but there is little headroom.

## 2. Estimated monthly cost

Approximate on-demand prices for **ap-south-1 (Mumbai)** or **us-east-1**. Check the [AWS Pricing Calculator](https://calculator.aws/) for your region before deploying.

| Item | Approx. US$/month |
|---|---|
| t4g.small, running 24×7 | 9–13 |
| 20 GB gp3 EBS volume | 1.6–2 |
| Public IPv4 address | 3.6 |
| Data transfer (light demo traffic) | < 1 |
| Domain name (optional) | ~1 (≈ US$10–12 a year) |
| **Total** | **≈ 15–19** |

**Cutting costs**

- Stop the instance when you're not showing the demo; you then pay only for EBS (and the IPv4 address, if it's an Elastic IP).
- New AWS accounts get free-tier credits that can cover the first months.
- Lightsail's 2 GB bundle (about US$12 a month) includes the IPv4 address and data transfer.
- Don't add a load balancer, NAT gateway or managed database; none is needed.

## 3. Launch the instance

1. **AMI:** Ubuntu Server 24.04 LTS (Arm64 for t4g).
2. **Storage:** 20 GB gp3.
3. **Key pair:** create or choose one for SSH.
4. **Security group:**

   | Type | Port | Source | Why |
   |---|---|---|---|
   | SSH | 22 | **Your IP only** | Administration |
   | HTTP | 80 | 0.0.0.0/0 | Let's Encrypt challenge and redirect to HTTPS |
   | HTTPS | 443 (TCP and UDP) | 0.0.0.0/0 | Public dashboard (UDP for HTTP/3) |

   Don't open 3000, 9090, 9093, 8080 or 9100.

5. **Elastic IP (optional):** allocate one and associate it, so the address survives stop/start.

## 4. Point a domain at it

Create a DNS **A record**, for example `monitor.example.com`, pointing to the instance's public IP. Wait until `dig +short monitor.example.com` returns that IP; Caddy needs this to get a certificate.

## 5. Install Docker and the host firewall

```bash
ssh -i your-key.pem ubuntu@<public-ip>

sudo apt update && sudo apt upgrade -y
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER && newgrp docker
sudo systemctl enable --now docker

sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443
sudo ufw --force enable
```

> Docker publishes ports by editing iptables directly, which can bypass ufw. That's why this stack binds Prometheus and Grafana to `127.0.0.1` and gives cAdvisor and Node Exporter no host ports: the security group and the bindings are the real protection, and ufw is a second layer.

## 6. Deploy

```bash
git clone https://github.com/joyjeetchakraborty/devops-observability-stack.git
cd devops-observability-stack
cp .env.example .env
nano .env        # set GRAFANA_ADMIN_PASSWORD and DOMAIN=monitor.example.com

docker compose -f compose.yaml -f compose.public.yaml up -d --build
docker compose -f compose.yaml -f compose.public.yaml ps
docker logs caddy --tail 20     # look for "certificate obtained successfully"
```

Open `https://monitor.example.com`: the dashboard loads with a trusted certificate and no login.

## 7. Administer it

Grafana's login is blocked on the public site. Use an SSH tunnel:

```bash
ssh -i your-key.pem -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 -L 9093:127.0.0.1:9093 ubuntu@<public-ip>
```

Then open http://localhost:3000, http://localhost:9090 and http://localhost:9093 (Alertmanager) on your own machine.

## 8. Verify

- [ ] `https://<domain>` shows the dashboard without logging in
- [ ] `https://<domain>/login`, `/admin` and `/explore` return "Not available on the public demo."
- [ ] `http://<domain>` redirects to HTTPS
- [ ] Ports 3000, 9090, 9093, 8080 and 9100 are unreachable from outside (`nc -zv <public-ip> 9090` fails)
- [ ] After `sudo reboot`, every container comes back and the dashboard keeps its history

## 9. Tear down

```bash
docker compose -f compose.yaml -f compose.public.yaml down -v
```

Then terminate the instance, release the Elastic IP (an unattached one is still billed) and delete the DNS record.
