#!/usr/bin/env node
/**
 * Headless Chrome DevTools Protocol screenshot driver (Node 22, stdlib only).
 *
 * Usage:
 *   node frontend/pharma/dev/shoot.mjs --config /tmp/shots.json
 *
 * Manifest format:
 *   {
 *     "steps": [
 *       {
 *         "url": "http://127.0.0.1:8095/",
 *         "width": 1440,
 *         "height": 900,
 *         "file": "/tmp/pharma-shots/landing-1440.png",
 *         "typeInto": { "selector": "#shop-name-input", "text": "Gupta Medicos" },
 *         "signIn": { "phone": "+919999900001", "emulator": "http://127.0.0.1:9099" },
 *         "waitSelector": ".checklist-card",
 *         "waitMs": 600
 *       }
 *     ]
 *   }
 */

import { spawn } from 'node:child_process';
import fs from 'node:fs/promises';
import path from 'node:path';

const PROJECT_ID = 'demo-maneeo-pharma';

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

async function waitForDevTools(port, timeoutMs = 15000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`http://127.0.0.1:${port}/json/list`);
      if (res.ok) {
        const targets = await res.json();
        const page = targets.find((t) => t.type === 'page' && t.webSocketDebuggerUrl);
        if (page) return page.webSocketDebuggerUrl;
      }
    } catch {
      // retry
    }
    await sleep(150);
  }
  throw new Error('Timed out waiting for Chrome DevTools');
}

class CDPClient {
  constructor(ws) {
    this.ws = ws;
    this.seq = 0;
    this.pending = new Map();
    ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(String(ev.data));
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) reject(new Error(msg.error.message || JSON.stringify(msg.error)));
        else resolve(msg.result);
      }
    });
  }

  send(method, params = {}) {
    const id = ++this.seq;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  async eval(expression) {
    const res = await this.send('Runtime.evaluate', {
      expression,
      awaitPromise: true,
      returnByValue: true,
    });
    if (res.exceptionDetails) {
      throw new Error(`Eval error: ${JSON.stringify(res.exceptionDetails)}`);
    }
    return res.result?.value;
  }

  close() {
    try {
      this.ws.close();
    } catch {
      // ignore
    }
  }
}

async function waitForSelector(cdp, selector, timeoutMs = 12000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const found = await cdp.eval(`Boolean(document.querySelector(${JSON.stringify(selector)}))`);
    if (found) return true;
    await sleep(150);
  }
  return false;
}

async function waitForReady(cdp, timeoutMs = 10000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const state = await cdp.eval('document.readyState');
    if (state === 'complete') return;
    await sleep(100);
  }
}

async function driveSignIn(cdp, { phone, emulator = 'http://127.0.0.1:9099' }) {
  const digits = String(phone).replace(/\D/g, '').slice(-10);
  const fullPhone = `+91${digits}`;

  const alreadySignedIn = await cdp.eval(`!location.pathname.includes('/signin') && Boolean(document.querySelector('.app-rail, .app-bottom-bar'))`);
  if (alreadySignedIn) return;

  const hasPhoneInput = await waitForSelector(cdp, '#signin-phone', 10000);
  if (!hasPhoneInput) {
    throw new Error('Could not find #signin-phone on sign-in screen');
  }

  await cdp.eval(`(() => {
    const input = document.querySelector('#signin-phone');
    input.value = ${JSON.stringify(digits)};
    input.dispatchEvent(new Event('input', { bubbles: true }));
    document.querySelector('#signin-send-btn').click();
  })()`);

  const hasOtp = await waitForSelector(cdp, '#signin-otp:not([hidden])', 12000);
  if (!hasOtp) {
    const errText = await cdp.eval(`document.querySelector('.banner--error')?.textContent || ''`);
    throw new Error(`OTP step did not appear. Error: ${errText}`);
  }

  // Read verification code from the local Firebase Auth emulator
  let code = null;
  const deadline = Date.now() + 8000;
  while (Date.now() < deadline && !code) {
    const res = await fetch(`${emulator.replace(/\/$/, '')}/emulator/v1/projects/${PROJECT_ID}/verificationCodes`);
    if (res.ok) {
      const data = await res.json();
      const codes = Array.isArray(data.verificationCodes) ? data.verificationCodes : [];
      const match = [...codes].reverse().find((c) => c.phoneNumber === fullPhone);
      if (match?.code) code = match.code;
    }
    if (!code) await sleep(200);
  }
  if (!code) {
    throw new Error(`No emulator verification code found for ${fullPhone}`);
  }

  await cdp.eval(`(() => {
    const input = document.querySelector('#signin-otp');
    input.value = ${JSON.stringify(code)};
    input.dispatchEvent(new Event('input', { bubbles: true }));
    document.querySelector('#signin-verify-btn').click();
  })()`);

  const signedInDeadline = Date.now() + 15000;
  while (Date.now() < signedInDeadline) {
    const ok = await cdp.eval(
      `!location.pathname.includes('/signin') && Boolean(document.querySelector('.app-rail, .app-bottom-bar, .app-solo'))`
    );
    if (ok) return;
    await sleep(200);
  }
  throw new Error('Timed out waiting for dashboard after OTP verification');
}

async function runManifest(manifest) {
  const port = 9222 + Math.floor(Math.random() * 400);
  const userDataDir = `/tmp/pharma-chrome-${Date.now()}`;
  const chrome = spawn(
    'google-chrome',
    [
      '--headless=new',
      '--disable-gpu',
      '--no-sandbox',
      '--hide-scrollbars',
      `--remote-debugging-port=${port}`,
      `--user-data-dir=${userDataDir}`,
      'about:blank',
    ],
    { stdio: 'ignore' }
  );

  let cdp = null;
  try {
    const wsUrl = await waitForDevTools(port);
    const ws = new WebSocket(wsUrl);
    await new Promise((resolve, reject) => {
      ws.addEventListener('open', resolve, { once: true });
      ws.addEventListener('error', reject, { once: true });
    });
    cdp = new CDPClient(ws);
    await cdp.send('Page.enable');
    await cdp.send('Runtime.enable');

    for (const step of manifest.steps || []) {
      const width = step.width || 1440;
      const height = step.height || 900;
      await cdp.send('Emulation.setDeviceMetricsOverride', {
        width,
        height,
        deviceScaleFactor: 1,
        mobile: width < 600,
      });

      await cdp.send('Page.navigate', { url: step.url });
      await waitForReady(cdp);
      await sleep(step.initialWaitMs ?? 450);

      if (step.signIn) {
        const cfg = typeof step.signIn === 'string' ? { phone: step.signIn } : step.signIn;
        await driveSignIn(cdp, cfg);
        // Re-navigate to requested URL if sign-in landed elsewhere
        const currentUrl = await cdp.eval('location.href');
        if (currentUrl !== step.url && !step.url.endsWith('/signin')) {
          await cdp.send('Page.navigate', { url: step.url });
          await waitForReady(cdp);
          await sleep(450);
        }
      }

      if (step.typeInto) {
        const { selector, text } = step.typeInto;
        await waitForSelector(cdp, selector, 8000);
        await cdp.eval(`(() => {
          const el = document.querySelector(${JSON.stringify(selector)});
          if (!el) throw new Error('Selector not found: ' + ${JSON.stringify(selector)});
          el.focus();
          el.value = ${JSON.stringify(text)};
          el.dispatchEvent(new Event('input', { bubbles: true }));
          el.dispatchEvent(new Event('change', { bubbles: true }));
        })()`);
        await sleep(300);
      }

      if (step.waitSelector) {
        await waitForSelector(cdp, step.waitSelector, 10000);
      }

      await sleep(step.waitMs ?? 500);

      await fs.mkdir(path.dirname(step.file), { recursive: true });
      const shot = await cdp.send('Page.captureScreenshot', { format: 'png' });
      await fs.writeFile(step.file, Buffer.from(shot.data, 'base64'));
      console.log(`captured ${step.file} (${width}x${height})`);
    }
  } finally {
    if (cdp) cdp.close();
    chrome.kill('SIGTERM');
    await sleep(300);
    try {
      chrome.kill('SIGKILL');
    } catch {
      // already gone
    }
    await fs.rm(userDataDir, { recursive: true, force: true }).catch(() => {});
  }
}

async function main() {
  const args = process.argv.slice(2);
  const idx = args.indexOf('--config');
  if (idx === -1 || !args[idx + 1]) {
    console.error('Usage: node frontend/pharma/dev/shoot.mjs --config <manifest.json>');
    process.exit(1);
  }
  const raw = await fs.readFile(args[idx + 1], 'utf-8');
  await runManifest(JSON.parse(raw));
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
