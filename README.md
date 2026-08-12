
# kimi-claw-infra

Reproducible infrastructure overlay for the Kimi/OpenClaw VM.

This repository captures the custom setup built around the Kimi-provisioned
OpenClaw VM. It deliberately does **not** try to reproduce Kimi's proprietary
base image or reinstall OpenClaw itself from scratch.

## Gateway functional watchdog

`watchdog/` and `systemd/kimi-claw-watchdog.*` provide a root-managed
functional watchdog for the provider-managed OpenClaw Gateway. See
[`watchdog/README.md`](watchdog/README.md) for its health signal, restart
policy, installation, and safe test mode.

```text
apps / automations (user claw)
        |
        | nftables: direct non-loopback egress DENIED
        v
127.0.0.1:1055 SOCKS5 + HTTP
        |
        v
tailscaled (user tailscale-claw)
--tun=userspace-networking
        |
        v
Tailscale
   |             |
   v             v
ds223-fernando   pi
primary          fallback
   \             /
        Internet
```

Hard invariant:

```text
claw -> VM native/Singapore Internet    DENY
claw -> localhost:1055 -> exit node     ALLOW
no permitted exit node                  NO INTERNET
tailscale0                               MUST NOT EXIST
```

## Managed by this repo

- workload user `claw`;
- daemon user `tailscale-claw`;
- pinned static Tailscale binaries in `/opt/tailscale-claw/bin`;
- userspace networking only;
- SOCKS5 + HTTP proxy on `127.0.0.1:1055`;
- nftables kill switch for `claw`;
- fail-closed proxy gate;
- NAS primary / Pi secondary exit-node policy;
- fast failover to Pi;
- hourly NAS retry while Pi is active;
- OpenSSH via private Tailscale Serve;
- OpenClaw `AGENTS.md` policy and three workspace skills;
- verification, diagnostics, inventory and rollback.

## Never commit

Do not commit:

- `/var/lib/tailscale-claw/` or any `tailscaled.state`;
- Tailscale auth keys;
- SSH private keys;
- OpenClaw/Kimi/API tokens;
- browser cookies/credentials;
- `config.env`.

## Bootstrap

Use the Kimi provider terminal for first recovery because SSH through the
tailnet is not available until Tailscale is authenticated.

```bash
cp config.env.example config.env
nano config.env
sudo ./bootstrap.sh
```

If login is required, complete the Tailscale URL and rerun the bootstrap.

Optional one-shot noninteractive authentication:

```bash
TS_AUTHKEY='tskey-auth-...' sudo -E ./bootstrap.sh
```

Never store that auth key in Git.

## Verification

```bash
sudo ./verify.sh
```

Core expectations:

```text
PASS tailscaled service
PASS SOCKS/HTTP proxy
PASS tailscale0 absent
PASS claw direct Internet blocked
PASS claw proxied Internet
PASS failover timer/state
PASS SSH Tailscale Serve
PASS OpenClaw policy/skills
```

## Common commands

```bash
sudo make verify
sudo make diagnostics
sudo make inventory

sudo systemctl status tailscale-claw
sudo systemctl status tailscale-claw-failover.timer
sudo cat /run/tailscale-claw/failover.state
sudo journalctl -t tailscale-claw-failover -n 50 --no-pager

sudo /opt/tailscale-claw/bin/tailscale \
  --socket=/run/tailscale-claw/tailscaled.sock status
```

From a tailnet device:

```bash
ssh claw@kimi-claw
scp file.tar.gz claw@kimi-claw:/home/claw/
```

`bootstrap.sh` is intended to be idempotent and preserve an existing Tailscale
identity.

Emergency rollback:

```bash
sudo ./rollback.sh
```

Rollback does not delete Tailscale identity/state.

See `docs/` for architecture, disaster recovery, app onboarding and boundaries.
