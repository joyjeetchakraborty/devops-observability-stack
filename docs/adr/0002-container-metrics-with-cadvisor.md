# ADR 0002: cAdvisor for container metrics, aggregated by name

**Status:** Accepted, November 2026

## Context

The dashboard needs per-container CPU, memory and network metrics, a running/stopped count and history that stays readable when containers are recreated.

## Options considered

1. **cAdvisor:** the de facto standard exporter for container resource usage, reading cgroups directly.
2. **Docker Engine's built-in metrics endpoint:** exposes engine-level metrics only, not per-container resource usage.
3. **A Docker-API exporter:** adds container state, health and restart counts, but is another moving part with access to the Docker socket.

## Decision

Use **cAdvisor** (v0.61.1, `--docker_only`), with unneeded metric groups disabled (`percpu`, `sched`, `tcp`, `udp`, `hugetlb` and others) to keep cardinality and memory low. Node Exporter covers the host.

All dashboard queries aggregate **by container `name`**, never by the cgroup `id`, because the ID changes every time Compose recreates a container.

## Consequences

- ✅ CPU, memory (working set), memory against limits, network and uptime for every container, with no Docker socket exposed to an exporter.
- ✅ A recreated container stays one continuous line on every chart.
- ⚠️ cAdvisor has no restart counter and no Docker health status. The dashboard shows **uptime** (which resets on restart) instead.
- ⚠️ "Stopped" is inferred: a container seen in the last hour but not in the last 60 seconds. A container stopped for more than an hour drops out of the count.
- A Docker-API exporter can be added later if restart counts or health status become requirements.
