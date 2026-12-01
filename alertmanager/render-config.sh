#!/bin/sh
# Builds the Alertmanager config from environment variables (set in .env).
# Alertmanager does not read environment variables itself, so this runs at container start.
# Every notification channel is opt-in: it is added only when its variables are set.
# With none set, alerts still appear in the Alertmanager UI and on the Grafana dashboard.
#
# Usage: sh render-config.sh <output-file>
set -eu

out="${1:?usage: render-config.sh <output-file>}"

# Single-quote a value for YAML (a single quote inside is written as two).
q() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }

channels=""

{
  cat <<'EOF'
# Generated at container start by render-config.sh. Do not edit; change .env instead.
global:
  resolve_timeout: 5m

route:
  receiver: notify
  group_by: [alertname, name, instance]
  group_wait: 30s       # wait for related alerts before the first notification
  group_interval: 5m    # batch new alerts in an existing group
  repeat_interval: 4h   # re-send while an alert is still firing

inhibit_rules:
  # Disk above 95% (critical) hides the 90% warning for the same disk.
  - source_matchers: [alertname="HostDiskSpaceCritical"]
    target_matchers: [alertname="HostDiskSpaceLow"]
    equal: [instance, mountpoint]
  # If cAdvisor is down every container looks stopped; report the cause only.
  - source_matchers: [alertname="TargetDown", job="cadvisor"]
    target_matchers: [alertname="ContainerDown"]

receivers:
  - name: notify
EOF

  # ---- Email (SMTP) ----
  if [ -n "${ALERT_EMAIL_TO:-}" ] && [ -n "${SMTP_SMARTHOST:-}" ]; then
    channels="$channels email"
    echo "    email_configs:"
    echo "      - to: $(q "$ALERT_EMAIL_TO")"
    echo "        from: $(q "${SMTP_FROM:-$ALERT_EMAIL_TO}")"
    echo "        smarthost: $(q "$SMTP_SMARTHOST")"
    if [ -n "${SMTP_USERNAME:-}" ]; then
      echo "        auth_username: $(q "$SMTP_USERNAME")"
      echo "        auth_password: $(q "${SMTP_PASSWORD:-}")"
    fi
    echo "        require_tls: ${SMTP_REQUIRE_TLS:-true}"
    echo "        send_resolved: true"
  fi

  # ---- Slack (incoming webhook) ----
  if [ -n "${SLACK_WEBHOOK_URL:-}" ]; then
    channels="$channels slack"
    echo "    slack_configs:"
    echo "      - api_url: $(q "$SLACK_WEBHOOK_URL")"
    if [ -n "${SLACK_CHANNEL:-}" ]; then
      echo "        channel: $(q "$SLACK_CHANNEL")"
    fi
    echo "        send_resolved: true"
    cat <<'EOF'
        title: '[{{ .Status | toUpper }}{{ if eq .Status "firing" }}:{{ .Alerts.Firing | len }}{{ end }}] {{ .CommonLabels.alertname }}'
        text: |-
          {{ range .Alerts }}*{{ .Labels.severity | toUpper }}* {{ .Annotations.summary }}
          {{ .Annotations.description }}
          {{ end }}
EOF
  fi

  # ---- Generic webhook (Teams via a connector, n8n, a ticketing system, ...) ----
  if [ -n "${ALERT_WEBHOOK_URL:-}" ]; then
    channels="$channels webhook"
    echo "    webhook_configs:"
    echo "      - url: $(q "$ALERT_WEBHOOK_URL")"
    echo "        send_resolved: true"
  fi
} > "$out"

echo "render-config: notification channels:${channels:- none (alerts visible in the UI and Grafana only)}" >&2
