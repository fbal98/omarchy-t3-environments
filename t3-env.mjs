// Lists and switches T3 Code environments by calling the running app's own
// "environment-catalog:set-enabled" command over its loopback DevTools port.
//   status | set <environment-id> <on|off> | setup | unsetup
import { copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join } from "node:path";

const config = process.env.XDG_CONFIG_HOME || join(homedir(), ".config");
const portFile = process.env.T3_ENV_PORT_FILE || join(config, "t3code-v2", "DevToolsActivePort");
const launcher = process.env.T3_ENV_LAUNCHER || join(homedir(), ".local/share/applications/t3code.desktop");
const systemLauncher = process.env.T3_ENV_SYSTEM_LAUNCHER || "/usr/share/applications/t3code.desktop";
const FLAG = "--remote-debugging-port=0";

const finish = (value) => {
  process.stdout.write(JSON.stringify(value) + "\n", () => process.exit(value.ok ? 0 : 1));
};
const launcherReady = () => {
  try { return /^Exec=.*--remote-debugging-port=0/m.test(readFileSync(launcher, "utf8")); } catch { return false; }
};
const fail = (code, message) => finish({ ok: false, code, message, launcherReady: launcherReady() });

// Runs inside the app page. `change` is null for a plain read.
async function inPage(change) {
  const url = [...document.querySelectorAll("script[src],link[rel=modulepreload]")]
    .map((e) => e.src || e.href).find((u) => /\/ownerWindow-[^/]+\.js$/.test(u));
  if (!url) return { ok: false, code: "incompatible", message: "This T3 Code version is not supported." };
  const values = Object.values(await import(url));
  const has = (x, keys) => { try { return keys.every((k) => typeof x[k] === "function"); } catch { return false; } };
  const catalog = values.find((x) => { try { return x.setEnabled.label === "environment-catalog:set-enabled"; } catch { return false; } });
  const registry = values.find((x) => x && typeof x === "object" && has(x, ["get", "set", "subscribe", "mount", "refresh", "getNodes"]));
  // The app's own runAtomCommand(registry, command, input, options = {}, reporter = console).
  const run = values.find((x) => typeof x === "function" && x.toString().includes(".run(")
    && /^(async )?function [\w$]+\([\w$]+,[\w$]+,[\w$]+,[\w$]+=\{\},[\w$]+=console\)/.test(x.toString()));
  if (!catalog || !registry || !run) return { ok: false, code: "incompatible", message: "This T3 Code version is not supported." };
  const entries = () => registry.get(catalog.catalogValueAtom).entries;
  const isLocal = (e) => e.target._tag === "PrimaryConnectionTarget" || /^local:/.test(e.target.connectionId || "");
  if (change) {
    const entry = entries().get(change.id);
    if (!entry) return { ok: false, code: "missing", message: "That environment is no longer saved." };
    if (isLocal(entry)) return { ok: false, code: "local", message: "The local environment stays on." };
    const result = await run(registry, catalog.setEnabled, { environmentId: change.id, enabled: change.enabled });
    if (result._tag !== "Success") return { ok: false, code: "failed", message: "T3 Code could not switch that environment." };
    for (let i = 0; i < 20 && entries().get(change.id)?.enabled !== change.enabled; i++) await new Promise((r) => setTimeout(r, 50));
    if (entries().get(change.id)?.enabled !== change.enabled) return { ok: false, code: "failed", message: "The switch did not take effect." };
  }
  const route = { PrimaryConnectionTarget: "This machine", RelayConnectionTarget: "T3 Connect", BearerConnectionTarget: "Direct", SshConnectionTarget: "SSH" };
  return {
    ok: true,
    environments: [...entries()].map(([id, e]) => {
      let phase = "off";
      if (e.enabled) { try { phase = registry.get(catalog.stateAtom(id)).value.phase; } catch { phase = "unknown"; } }
      return { id, label: e.target.label, enabled: e.enabled, local: isLocal(e), phase, route: isLocal(e) ? "This machine" : route[e.target._tag] || "Remote" };
    }).sort((a, b) => b.local - a.local || a.label.localeCompare(b.label)),
  };
}

async function call(change) {
  let page;
  try {
    const port = Number(readFileSync(portFile, "utf8").split("\n")[0]);
    const response = await fetch(`http://127.0.0.1:${port}/json/list`, { signal: AbortSignal.timeout(2000) });
    page = (await response.json()).find((t) => t.type === "page" && t.url.startsWith("t3code://app"));
  } catch { return fail("unreachable", "T3 Code is not running with panel control."); }
  if (!page) return fail("unreachable", "The T3 Code window is not open.");
  const socket = new WebSocket(page.webSocketDebuggerUrl);
  const timer = setTimeout(() => fail("timeout", "T3 Code did not answer."), 10000);
  socket.onerror = () => { clearTimeout(timer); fail("unreachable", "Could not reach T3 Code."); };
  socket.onopen = () => socket.send(JSON.stringify({ id: 1, method: "Runtime.evaluate", params: {
    expression: `(${inPage})(${JSON.stringify(change)})`, awaitPromise: true, returnByValue: true } }));
  socket.onmessage = (event) => {
    const reply = JSON.parse(event.data);
    if (reply.id !== 1) return;
    clearTimeout(timer);
    const value = reply.result?.result?.value;
    value ? finish(value) : fail("incompatible", "This T3 Code version is not supported.");
  };
}

// Adds or removes the control port flag in the user's own launcher entry.
function setLauncher(wanted) {
  try {
    if (launcherReady() !== wanted) {
      if (!existsSync(launcher)) {
        mkdirSync(dirname(launcher), { recursive: true });
        copyFileSync(systemLauncher, launcher);
      }
      const text = readFileSync(launcher, "utf8");
      const next = wanted
        ? text.replace(/^(Exec=.*?)(\s+%[uUfF])?$/m, (_, exec, field) => `${exec} ${FLAG}${field || ""}`)
        : text.replaceAll(` ${FLAG}`, "");
      copyFileSync(launcher, `${launcher}.bak.${Date.now()}`);
      writeFileSync(launcher, next);
    }
    if (launcherReady() !== wanted) throw new Error("launcher unchanged");
    finish({ ok: true, launcherReady: wanted });
  } catch { fail("setup", "Could not update the T3 Code launcher. See the plugin README for manual setup."); }
}

const [action = "status", id, state] = process.argv.slice(2);
if (action === "status") await call(null);
else if (action === "set" && id && (state === "on" || state === "off")) await call({ id, enabled: state === "on" });
else if (action === "setup") setLauncher(true);
else if (action === "unsetup") setLauncher(false);
else fail("usage", "Usage: t3-env status | set <environment-id> <on|off> | setup | unsetup");
