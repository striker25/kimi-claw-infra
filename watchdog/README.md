# OpenClaw Gateway watchdog

This is a systemd system timer because the inspected VM runs OpenClaw in the
root-managed plane while the SSH user `claw` has no Gateway configuration or
service.  The check is functional: it executes the installed version's
official `openclaw gateway health --json --timeout 15000`, rather than checking
whether a process is active.

Root's local CLI is not paired to this Gateway. Its explicit WebSocket close
`1008 pairing required` is classified as **healthy transport**: the listener,
authentication handler, and Gateway event loop answered a protocol request.
Timeouts, connection failures, abnormal closes, and any other CLI error remain
unhealthy. This limited-health result is recorded in `last_probe.txt`; set
`ALLOW_PAIRING_REQUIRED_HEALTH=false` only after supplying a paired RPC
credential to the watchdog.

Policy defaults:

- one probe 60 seconds after the preceding run completes;
- three consecutive functional failures before recovery;
- capture diagnostics before a restart;
- restart the explicitly verified systemd unit and scope, avoiding an
  assumption about whether the provider uses a system or root-user unit;
- verify recovery with up to three functional probes;
- cooldown of 180 seconds and a circuit breaker of three restarts per 30
  minutes;
- diagnostics retained for 14 days and capped at 30 directories.
- diagnostic collection has a hard 90-second budget; a blocked filesystem or
  journal cannot prevent recovery.

The root-only runtime locations are `/etc/kimi-claw-watchdog` and
`/var/lib/kimi-claw-watchdog`.  They are intentionally outside the repository
and contain no committed credentials.

This Kimi Claw VM uses root's systemd user manager and
`openclaw-gateway.service`; the supplied environment file records that verified
scope. The watchdog refuses a restart if either setting is missing or invalid.

## Installation on the Kimi Claw VM

Run as root after the staging directory has been copied to `/home/claw`:

```bash
loginctl enable-linger root
systemctl start user@0.service
install -d -o root -g root -m 0755 /usr/local/lib/kimi-claw-watchdog /etc/kimi-claw-watchdog
install -d -o root -g root -m 0700 /var/lib/kimi-claw-watchdog /var/lib/kimi-claw-watchdog/diagnostics
install -o root -g root -m 0700 /home/claw/kimi-claw-ops/watchdog/watchdog.sh /usr/local/lib/kimi-claw-watchdog/watchdog.sh
install -o root -g root -m 0600 /home/claw/kimi-claw-ops/watchdog/watchdog.env.example /etc/kimi-claw-watchdog/watchdog.env
install -o root -g root -m 0644 /home/claw/kimi-claw-ops/systemd/kimi-claw-watchdog.service /etc/systemd/system/kimi-claw-watchdog.service
install -o root -g root -m 0644 /home/claw/kimi-claw-ops/systemd/kimi-claw-watchdog.timer /etc/systemd/system/kimi-claw-watchdog.timer
systemctl daemon-reload
XDG_RUNTIME_DIR=/run/user/0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/0/bus systemctl --user enable --now openclaw-gateway.service
systemctl enable --now kimi-claw-watchdog.timer
systemctl start kimi-claw-watchdog.service
```

Verify the Gateway before relying on the timer:

```bash
XDG_RUNTIME_DIR=/run/user/0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/0/bus systemctl --user --no-pager status openclaw-gateway.service
/usr/bin/openclaw gateway health --json --timeout 15000
systemctl --no-pager status kimi-claw-watchdog.timer kimi-claw-watchdog.service
```

## Safe test mode

This mode never invokes OpenClaw, systemctl, or a real restart. Use temporary
state directories so it cannot affect production counters or cooldowns:

```bash
test_dir=$(mktemp -d)
sudo env WATCHDOG_CONFIG_FILE=/dev/null \
  STATE_DIR="$test_dir/state" DIAGNOSTICS_DIR="$test_dir/diagnostics" \
  WATCHDOG_TEST_MODE=1 WATCHDOG_TEST_PROBE_RESULT=fail \
  /usr/local/lib/kimi-claw-watchdog/watchdog.sh
sudo rm -rf -- "$test_dir"
```

Run it three times to exercise the threshold; the third invocation records a
simulated restart only.

To exercise this VM's pairing-required classification without contacting the
Gateway, replace `WATCHDOG_TEST_PROBE_RESULT=fail` with
`WATCHDOG_TEST_PROBE_RESULT=pairing-required`; it exits successfully and writes
`classification=healthy-websocket-pairing-required` to the temporary state.
