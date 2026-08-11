
---
name: playwright-on-claw
description: Install, configure, or run Playwright/Chromium/browser automation while ensuring browser traffic from `claw` cannot use native VM egress.
user-invocable: true
metadata:
  openclaw:
    os: ["linux"]
---

# Playwright/browser automation on `claw`

Browser processes run as `claw`.

Configure the browser proxy explicitly:

```js
const { chromium } = require('playwright');

const browser = await chromium.launch({
  proxy: {
    server: 'socks5://127.0.0.1:1055',
  },
});
```

Playwright Test:

```ts
import { defineConfig } from '@playwright/test';

export default defineConfig({
  use: {
    proxy: {
      server: 'socks5://127.0.0.1:1055',
    },
  },
});
```

Do not rely only on shell proxy variables for browser traffic.

Root may install only required OS/browser dependencies. The browser itself
should run as `claw`.

Before trusting an automation:

1. visit a public IP-echo page from Playwright;
2. confirm it sees an allowed exit-node IP;
3. confirm direct `curl` as `claw` without proxy variables still fails.

Never weaken the firewall for browser compatibility.
