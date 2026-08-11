
# Security boundaries and limitations

This design prevents accidental/application-level egress leakage from `claw`
through the VM's native Internet connection.

## Strong properties

- `claw` cannot emit normal IP traffic over non-loopback interfaces.
- Proxy-less clients under `claw` fail closed.
- Tailscale runs without TUN/kernel routing.
- `claw` cannot control the Tailscale LocalAPI socket.
- Loss of both permitted exit nodes closes the local proxy gate.

## Limitations

- root is outside the `claw` UID kill switch and retains native networking.
- a root compromise can change nftables/services/users.
- a privileged local relay service could proxy on behalf of `claw`; install
  trusted host services only.
- tailnet ACLs/grants remain an independent security layer.
- Tailscale identity/state is sensitive and must stay out of Git.
- this repo does not control Kimi/Alibaba cloud firewall policy.
