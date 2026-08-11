
---
name: install-claw-app
description: Install or update applications, CLIs, runtimes, dependencies, or automation tools for the isolated `claw` workload user.
user-invocable: true
metadata:
  openclaw:
    os: ["linux"]
---

# Install applications safely for `claw`

Hard constraints:

- final workload processes run as `claw`;
- `claw` intentionally has no direct Internet;
- networked software uses `127.0.0.1:1055`;
- never weaken `claw_killswitch` or `claw_proxy_gate`;
- never enable TUN or create `tailscale0`;
- proxy-incompatible software must fail safely.

Proxy constants:

```bash
HTTP_PROXY=http://127.0.0.1:1055
HTTPS_PROXY=http://127.0.0.1:1055
ALL_PROXY=socks5h://127.0.0.1:1055
```

Preferred paths:

```text
/home/claw/apps/<app>/
/home/claw/.local/bin/
/home/claw/.local/share/
/home/claw/.cache/
```

Execute as claw:

```bash
runuser -u claw -- bash -lc '<command>'
```

If proxy inheritance is uncertain:

```bash
runuser -u claw -- env \
  HTTP_PROXY=http://127.0.0.1:1055 \
  HTTPS_PROXY=http://127.0.0.1:1055 \
  ALL_PROXY=socks5h://127.0.0.1:1055 \
  bash -lc '<command>'
```

For Node, prefer project-local dependencies and respect the existing package
manager/lockfile.

For Python, prefer a project venv; never `sudo pip install` workload packages.

Root may install necessary OS packages, but must not install a global Tailscale
service.

Required leak test:

```bash
runuser -u claw -- env \
  -u ALL_PROXY -u all_proxy \
  -u HTTP_PROXY -u http_proxy \
  -u HTTPS_PROXY -u https_proxy \
  curl --max-time 5 https://ifconfig.me
```

must fail.

A proxied request must work, and `ip link show tailscale0` must report that the
device does not exist.
