
# Disaster recovery

## Assumption

A Kimi reset restores the provider's base VM/OpenClaw environment but removes
our custom overlay.

## Recovery

1. Open the Kimi provider terminal as root.
2. Obtain this private repository.
3. Create configuration:

   ```bash
   cp config.env.example config.env
   nano config.env
   ```

4. Add your SSH public key to `CLAW_SSH_PUBLIC_KEY` if desired.
5. Run:

   ```bash
   sudo ./bootstrap.sh
   ```

6. Authenticate Tailscale when prompted, or provide a one-shot auth key:

   ```bash
   TS_AUTHKEY='tskey-auth-...' sudo -E ./bootstrap.sh
   ```

7. Rerun bootstrap after authentication if needed.
8. Verify:

   ```bash
   sudo ./verify.sh
   ```

9. From a tailnet device:

   ```bash
   ssh claw@kimi-claw
   ```

10. Start a new OpenClaw session so restored `AGENTS.md` and skills reload.

## Emergency rollback

Use the Kimi provider console:

```bash
sudo ./rollback.sh
sudo ./scripts/diagnostics.sh
```

Rollback preserves Tailscale state.
