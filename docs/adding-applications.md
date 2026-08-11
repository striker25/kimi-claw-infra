
# Adding applications and automations

Internet-capable workload -> run as `claw`.

Prefer:

```text
/home/claw/apps/<name>
/home/claw/.local/bin
/home/claw/.local/share
```

Interactive login shells receive:

```text
HTTP_PROXY=http://127.0.0.1:1055
HTTPS_PROXY=http://127.0.0.1:1055
ALL_PROXY=socks5h://127.0.0.1:1055
```

Persistent services should declare proxy variables explicitly.

When software exposes native proxy configuration, use it explicitly too.

For Playwright:

```js
proxy: {
  server: 'socks5://127.0.0.1:1055'
}
```

Persistent workloads should normally use a systemd system service with:

```ini
User=claw
Group=claw
```

After adding a networked app:

1. verify its process UID is `claw`;
2. verify it works through the proxy;
3. verify direct proxy-less `curl` as `claw` still fails;
4. verify `tailscale0` does not exist.
