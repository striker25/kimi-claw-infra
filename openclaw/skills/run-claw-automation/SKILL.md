
---
name: run-claw-automation
description: Create or persist an automation/service that runs as the isolated `claw` user and reaches the Internet only through the Tailscale proxy.
user-invocable: true
metadata:
  openclaw:
    os: ["linux"]
---

# Persistent automations as `claw`

Prefer systemd system units with `User=claw`.

```ini
[Unit]
Description=<automation>
After=network-online.target tailscale-claw.service
Requires=tailscale-claw.service

[Service]
Type=simple
User=claw
Group=claw
WorkingDirectory=/home/claw/apps/<app>

Environment=HOME=/home/claw
Environment=HTTP_PROXY=http://127.0.0.1:1055
Environment=HTTPS_PROXY=http://127.0.0.1:1055
Environment=ALL_PROXY=socks5h://127.0.0.1:1055
Environment=NO_PROXY=localhost,127.0.0.1,::1

ExecStart=<absolute command>
Restart=on-failure
RestartSec=5
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
```

For schedules, prefer a systemd timer whose oneshot service also runs as
`claw`.

If exit nodes disappear, allow jobs to fail/retry. Never add direct-Internet
fallback.

When the application has native proxy support, configure it explicitly too.

Never run as root solely to make networking work, grant `CAP_NET_ADMIN`, alter
the kill switch, add bypass routes, or start kernel-mode/global Tailscale.
