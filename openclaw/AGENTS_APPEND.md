
<!-- BEGIN CLAW_VM_NETWORK_POLICY -->
## Kimi VM: hard network and application policy

This VM has deliberate per-user network isolation. Treat these rules as hard
operations policy.

### Roles

- OpenClaw may run with root-level host access.
- `claw` is the application/automation workload user.
- `tailscale-claw` owns the isolated Tailscale userspace daemon.
- New applications and automations should run as `claw` unless Fernando
  explicitly requests otherwise.

### Required Internet path

`claw` must never use the VM's native Singapore Internet egress.

`application (claw) -> 127.0.0.1:1055 -> Tailscale userspace proxy -> exit node -> Internet`

Local proxies:

- SOCKS5: `socks5://127.0.0.1:1055`
- proxy-side DNS: `socks5h://127.0.0.1:1055`
- HTTP/HTTPS proxy: `http://127.0.0.1:1055`

Exit policy:

1. `ds223-fernando` is primary.
2. `pi` is secondary.
3. Fail over to Pi if the NAS fails.
4. While on Pi, retry the NAS approximately hourly.
5. If neither permitted exit node works, `claw` intentionally has no Internet.

### Kill switch

nftables intentionally prevents UID `claw` from emitting Internet traffic over
non-loopback interfaces.

Therefore:

- direct requests with proxy variables removed SHOULD fail;
- do not interpret that as broken networking;
- never disable `claw_killswitch` or `claw_proxy_gate` just to make software work;
- software that cannot use the proxy must fail safely rather than use native egress.

Managed tables:

- `inet claw_killswitch`
- `inet claw_proxy_gate`

### Tailscale safety

Tailscale MUST remain userspace/SOCKS only.

Never:

- create or enable `tailscale0`;
- enable TUN networking;
- install/start a normal global `tailscaled.service`;
- run `sudo tailscale up` against a global daemon;
- change host routes/DNS/firewall to make kernel-mode Tailscale work;
- give `claw` `CAP_NET_ADMIN`.

Managed daemon:

- `/opt/tailscale-claw/bin/tailscaled`
- socket `/run/tailscale-claw/tailscaled.sock`
- user `tailscale-claw`
- `--tun=userspace-networking`
- proxy `127.0.0.1:1055`

`claw` is intentionally unable to control the Tailscale LocalAPI socket.

### Installing applications

When Fernando asks to install software:

1. Read `install-claw-app`.
2. Install/run it as `claw`.
3. Prefer `/home/claw`.
4. Configure native proxy support when available.
5. Never solve proxy incompatibility by giving direct Internet to `claw`.
6. Root may install unavoidable OS dependencies.
7. Verify direct egress fails and proxied egress works.

For persistent jobs read `run-claw-automation`.
For Playwright/browser automation also read `playwright-on-claw`.

### Diagnostics

```bash
systemctl status tailscale-claw
systemctl status tailscale-claw-failover.timer
cat /run/tailscale-claw/failover.state
journalctl -t tailscale-claw-failover -n 50 --no-pager
nft list table inet claw_killswitch
nft list table inet claw_proxy_gate
ip link show tailscale0
ss -ltn | grep 1055
/opt/tailscale-claw/bin/tailscale --socket=/run/tailscale-claw/tailscaled.sock status
```

Expected invariant: `tailscale0` does not exist.
<!-- END CLAW_VM_NETWORK_POLICY -->
