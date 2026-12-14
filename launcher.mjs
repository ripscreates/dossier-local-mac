import { randomBytes } from "node:crypto";
import { spawn } from "node:child_process";
import {
  readFileSync,
  existsSync,
  openSync,
  readSync,
  closeSync,
  statSync,
} from "node:fs";
import { createServer } from "node:net";
import { homedir } from "node:os";
import { join, isAbsolute, basename } from "node:path";
import { fileURLToPath } from "node:url";
import { setTimeout as wait } from "node:timers/promises";
import { createInterface } from "node:readline";

const root = fileURLToPath(new URL(".", import.meta.url));
const host = "127.0.0.1",
  port = 43731,
  aiPort = 43732;
export const origin = "http://" + host + ":" + port;
const ai = "http://" + host + ":" + aiPort;
// The alias stays stable even if the selected file or its directory changes.
export const model = "dossier-local";
export function selectedModel(folder) {
  const file = join(folder, "model.json");
  if (!existsSync(file)) return null;
  const { path } = JSON.parse(readFileSync(file, "utf8"));
  if (path === null) return null;
  if (
    typeof path !== "string" ||
    !isAbsolute(path) ||
    !/\.gguf$/i.test(path) ||
    /^mmproj/i.test(basename(path)) ||
    !statSync(path).isFile()
  ) {
    throw Error("Choose a local GGUF chat model.");
  }
  const fd = openSync(path, "r");
  try {
    const header = Buffer.alloc(4);
    if (readSync(fd, header, 0, 4, 0) !== 4 || header.toString() !== "GGUF")
      throw Error("Invalid GGUF file.");
  } finally {
    closeSync(fd);
  }
  return path;
}

const llama = [
  "/opt/homebrew/bin/llama-server",
  "/usr/local/bin/llama-server",
].find((file) => existsSync(file));
const token = randomBytes(32).toString("hex");
const children = new Set();
let closing = false,
  server,
  brain;
const log = (message) => console.error(new Date().toISOString(), message);
const emit = (type, msg) => console.log(type + " " + msg);
const read = (name) => readFileSync(join(root, "Data", name), "utf8").trim();
process.umask(0o077);

async function available(p) {
  return new Promise((ok, fail) => {
    const probe = createServer();
    probe.once("error", () =>
      fail(
        new Error(
          "Port " +
            p +
            " is already in use. Quit any other copy of Dossier Local and try again.",
        ),
      ),
    );
    probe.listen(p, host, () => probe.close(ok));
  });
}
function run(command, args, env) {
  const p = spawn(command, args, {
    env,
    stdio: ["ignore", "ignore", "inherit"],
    cwd: root,
  });
  children.add(p);
  p.on("error", (e) => log(e.message));
  p.once("close", () => {
    children.delete(p);
    if (!closing && p === server)
      fatal(
        "The local Dossier server stopped. Check the log and reopen Dossier Local.",
      );
    if (!closing && p === brain)
      emit(
        "warn",
        "The local AI stopped. You can still edit and track applications. Choose a compatible model from the Dock menu, then restart.",
      );
  });
  return p;
}
export async function shutdown() {
  if (closing) return;
  closing = true;
  for (const p of children) p.kill("SIGTERM");
  for (let n = 0; n < 50 && children.size; n++) await wait(100);
  for (const p of children) p.kill("SIGKILL");
}
async function fatal(msg) {
  if (closing) return;
  emit("error", msg);
  await shutdown();
  process.exit(1);
}
async function ready(url, p) {
  const end = Date.now() + 90000;
  while (Date.now() < end && children.has(p) && !closing) {
    try {
      const r = await fetch(url, {
        signal: AbortSignal.timeout(1500),
        redirect: "error",
      });
      if (r.ok && (await r.json()).status === "ok") return true;
    } catch {}
    await wait(250);
  }
  return false;
}
export async function link() {
  if (!children.has(server)) throw Error("Dossier is not running.");
  const r = await fetch(origin + "/api/desktop/browser-link", {
    method: "POST",
    redirect: "error",
    headers: {
      "x-dossier-desktop-token": token,
      "content-type": "application/json",
    },
    body: "{}",
    signal: AbortSignal.timeout(8000),
  });
  const path = (await r.json()).path;
  if (!r.ok || !/^\/api\/desktop\/browser-sign-in\?code=[\w-]+$/.test(path))
    throw Error("Could not create a local sign-in link.");
  return origin + path;
}
export async function boot(data = join(root, "Data")) {
  const env = {
    HOME: homedir(),
    PATH: "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",
    LANG: "en_US.UTF-8",
    TMPDIR: process.env.TMPDIR || "/tmp",
  };
  if (!existsSync(join(data, "dossier.db")))
    throw Error(
      "The local Dossier database is missing. Restore the Data folder before opening.",
    );
  if (closing) return;
  await available(port);
  await available(aiPort);
  if (closing) return;
  let modelPath;
  try {
    modelPath = selectedModel(data);
  } catch {
    emit(
      "warn",
      "Cannot read the selected model. Choose a GGUF file from the Dock menu and restart. Editing and tracking still work.",
    );
  }
  if (modelPath && llama) {
    brain = run(
      llama,
      [
        "--offline",
        "--host",
        host,
        "--port",
        String(aiPort),
        "-m",
        modelPath,
        "--alias",
        model,
        "-c",
        "32768",
        "-np",
        "1",
        "--reasoning",
        "off",
        "--no-ui",
        "--sleep-idle-seconds",
        "300",
        "--log-disable",
      ],
      env,
    );
  } else if (modelPath) {
    emit(
      "warn",
      "Install llama.cpp with Homebrew to use local AI. Editing and tracking still work.",
    );
  }
  server = run(process.execPath, [join(root, "server/server.js")], {
    ...env,
    NODE_ENV: "production",
    NEXT_TELEMETRY_DISABLED: "1",
    CHECKPOINT_DISABLE: "1",
    PORT: String(port),
    HOSTNAME: host,
    DOSSIER_PASSWORD: read("hash"),
    DOSSIER_SECRET: read("secret"),
    DOSSIER_DESKTOP_TOKEN: token,
    DATABASE_URL: "file:" + join(data, "dossier.db"),
    DOSSIER_DATA_DIR: data,
    PLAYWRIGHT_BROWSERS_PATH: root,
    DOSSIER_API_URL: "http://127.0.0.1:1/v1",
    DOSSIER_TELEMETRY: "off",
    DOSSIER_JOBS_SOURCE: "off",
    ...(brain
      ? {
          DOSSIER_AI_PROVIDER: "local",
          DOSSIER_AI_URL: ai,
          DOSSIER_AI_MODEL: model,
          DOSSIER_AI_TIMEOUT_SECONDS: "600",
        }
      : {}),
  });
  if (!(await ready(origin + "/api/health", server)))
    throw Error("Dossier could not start. Check the local log for details.");
  if (brain && !(await ready(ai + "/health", brain)) && children.has(brain))
    emit(
      "warn",
      "The model is still loading. Wait a moment before importing a résumé.",
    );
}
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const input = createInterface({ input: process.stdin });
  const stop = async () => {
    if (!closing) {
      await shutdown();
      process.exit(0);
    }
  };
  for (const s of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(s, stop);
  input.on("close", stop);
  const startup = boot();
  const open = async () => {
    try {
      await startup;
      if (!closing) emit("open", await link());
    } catch (e) {
      await fatal(e.message);
    }
  };
  input.on("line", (s) => {
    if (s === "open") open();
    if (s === "quit") stop();
  });
  open();
}
