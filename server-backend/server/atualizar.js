// atualizar.js — Neo Royale: verificador de atualizações (GitHub Releases)
// Uso 1 (módulo):  import { getLatestRelease, buildAtualizarResponse } from "./atualizar.js";
// Uso 2 (CLI):     node atualizar.js [versaoInstalada]   -> imprime o status da Release e verifica a URL do APK
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

export const GITHUB_REPO = process.env.GITHUB_REPO || "mtsslvfrnnds-spec/Neo-royale";
export const GITHUB_LATEST_API = `https://api.github.com/repos/${GITHUB_REPO}/releases/latest`;
export const GITHUB_RELEASES_PAGE = `https://github.com/${GITHUB_REPO}/releases/latest`;
export const RAW_MANIFEST_URL = `https://raw.githubusercontent.com/${GITHUB_REPO}/main/atualizar.json`;
export const CACHE_TTL_MS = 2 * 60 * 1000;
export const MANIFEST_PATH =
  process.env.ATUALIZAR_MANIFEST_PATH || path.resolve(__dirname, "..", "..", "neo-royale-godot", "atualizar.json");

// Fallback local quando o GitHub está inacessível
const LOCAL_DEFAULT = {
  version: process.env.APP_VERSION || "0.13.0",
  versionCode: Number(process.env.APP_VERSION_CODE) || 13,
  title: "Neo Royale",
  changelog: [
    "v0.13.0: rolagem por toque nas Configurações, botões da partida na Ilha Verde corrigidos e otimizações mobile.",
  ],
  fileName: "NeoRoyale-TestBuild-v13.apk",
  fileSizeBytes: 0,
  downloadUrl:
    process.env.APK_DOWNLOAD_URL ||
    "https://github.com/mtsslvfrnnds-spec/Neo-royale/releases/download/v0.13.0/NeoRoyale-TestBuild-v13.apk",
  releasePageUrl: process.env.RELEASE_PAGE_URL || GITHUB_RELEASES_PAGE,
  publishedAt: "",
};

let cache = null; // { data, fetchedAt }
let inflight = null;

export function normalizeVersion(v) {
  let s = String(v ?? "").trim().toLowerCase();
  if (s.startsWith("v")) s = s.slice(1);
  const dash = s.indexOf("-");
  if (dash !== -1) s = s.slice(0, dash);
  return s;
}

export function parseSemver(v) {
  const parts = normalizeVersion(v).split(".");
  const out = [0, 0, 0];
  for (let i = 0; i < Math.min(3, parts.length); i++) {
    const m = /^\d+/.exec(parts[i]);
    out[i] = m ? Number(m[0]) : 0;
  }
  return out;
}

export function compareSemver(a, b) {
  const pa = parseSemver(a);
  const pb = parseSemver(b);
  for (let i = 0; i < 3; i++) {
    if (pa[i] > pb[i]) return 1;
    if (pa[i] < pb[i]) return -1;
  }
  return 0;
}

export function versionCodeFromVersion(v) {
  const [maj, min, pat] = parseSemver(v);
  // 0.14.0 -> 14 (convenção do projeto: versionCode = minor quando major == 0)
  if (maj === 0) return min;
  return maj * 100 + min;
}

function changelogLines(body) {
  return String(body || "")
    .split(/\r?\n/)
    .map((l) => l.replace(/^\s*[-*•]\s*/, "").replace(/^#+\s*/, "").replace(/\*\*/g, "").trim())
    .filter((l) => l.length > 0)
    .slice(0, 40);
}

export function parseGithubRelease(rel) {
  const tag = String(rel.tag_name || rel.name || "").trim();
  const version = normalizeVersion(tag);
  const assets = Array.isArray(rel.assets) ? rel.assets : [];
  const apk =
    assets.find((a) => String(a.name || "").toLowerCase().endsWith(".apk") && /neoroyale/i.test(String(a.name || ""))) ||
    assets.find((a) => String(a.name || "").toLowerCase().endsWith(".apk"));
  const bodyLines = changelogLines(rel.body);
  return {
    version,
    versionCode: versionCodeFromVersion(version),
    tag,
    title: String(rel.name || tag),
    changelog: bodyLines.length ? bodyLines : ["Nova versão do Neo Royale disponível."],
    fileName: apk ? String(apk.name) : "",
    fileSizeBytes: apk ? Number(apk.size) || 0 : 0,
    downloadUrl: apk ? String(apk.browser_download_url) : String(rel.html_url || GITHUB_RELEASES_PAGE),
    releasePageUrl: String(rel.html_url || GITHUB_RELEASES_PAGE),
    publishedAt: String(rel.published_at || ""),
    source: "github_releases",
  };
}

async function fetchJson(url, timeoutMs = 8000) {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), timeoutMs);
  try {
    const res = await fetch(url, {
      signal: ctrl.signal,
      headers: {
        Accept: "application/vnd.github+json",
        "User-Agent": "NeoRoyale-AtualizarJS/1.0",
        ...(process.env.GH_TOKEN && url.startsWith("https://api.github.com/")
          ? { Authorization: `Bearer ${process.env.GH_TOKEN}` }
          : {}),
      },
    });
    if (!res.ok) throw new Error(`HTTP ${res.status} em ${url}`);
    return await res.json();
  } finally {
    clearTimeout(t);
  }
}

function readManifestFallback() {
  try {
    const raw = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8"));
    if (raw && raw.version) {
      return {
        ...LOCAL_DEFAULT,
        ...raw,
        version: normalizeVersion(raw.version),
        changelog: Array.isArray(raw.changelog) ? raw.changelog : changelogLines(raw.changelog),
        source: "local_manifest",
      };
    }
  } catch {}
  return { ...LOCAL_DEFAULT, source: "local_default" };
}

export function writeManifest(data) {
  try {
    const manifest = {
      appName: "Neo Royale",
      version: data.version,
      latestVersion: data.version,
      versionCode: data.versionCode,
      title: data.title,
      changelog: data.changelog,
      fileName: data.fileName,
      fileSizeBytes: data.fileSizeBytes,
      downloadUrl: data.downloadUrl,
      apkUrl: data.downloadUrl,
      releasePageUrl: data.releasePageUrl,
      publishedAt: data.publishedAt,
      generatedBy: "server/atualizar.js",
      updatedAt: new Date().toISOString(),
    };
    const dir = path.dirname(MANIFEST_PATH);
    if (!fs.existsSync(dir)) return false;
    let prev = null;
    try {
      prev = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8"));
    } catch {}
    if (prev) {
      const a = { ...prev, updatedAt: 0 };
      const b = { ...manifest, updatedAt: 0 };
      if (JSON.stringify(a) === JSON.stringify(b)) return false;
    }
    const tmp = MANIFEST_PATH + ".tmp";
    fs.writeFileSync(tmp, JSON.stringify(manifest, null, 2) + "\n");
    fs.renameSync(tmp, MANIFEST_PATH);
    return true;
  } catch (err) {
    console.warn("[atualizar] Não foi possível gravar atualizar.json:", err.message);
    return false;
  }
}

/** Retorna a última release (cache de 2 min). Nunca lança: cai para manifesto local/padrão. */
export async function getLatestRelease({ force = false, writeManifestFile = true } = {}) {
  const now = Date.now();
  if (!force && cache && now - cache.fetchedAt < CACHE_TTL_MS) return { ...cache.data, cached: true };
  if (inflight) return inflight;
  inflight = (async () => {
    try {
      const rel = await fetchJson(GITHUB_LATEST_API);
      const data = parseGithubRelease(rel);
      if (!data.version) throw new Error("Release sem tag/versão");
      data.checkedAt = new Date().toISOString();
      data.offline = false;
      cache = { data, fetchedAt: Date.now() };
      if (writeManifestFile) writeManifest(data);
      return { ...data, cached: false };
    } catch (err) {
      if (cache) return { ...cache.data, cached: true, stale: true, error: err.message };
      const fb = readManifestFallback();
      fb.checkedAt = new Date().toISOString();
      fb.offline = true;
      fb.error = err.message;
      return fb;
    } finally {
      inflight = null;
    }
  })();
  return inflight;
}

/** Monta a resposta de GET /api/atualizar e /api/version. */
export async function buildAtualizarResponse(currentVersion = "", opts = {}) {
  const latest = await getLatestRelease(opts);
  const current = normalizeVersion(currentVersion);
  const hasUpdate = current ? compareSemver(latest.version, current) > 0 : false;
  return {
    ok: true,
    hasUpdate,
    currentVersion: current,
    latestVersion: latest.version,
    version: latest.version,
    versionCode: latest.versionCode,
    title: latest.title || "",
    fileName: latest.fileName || "",
    fileSizeBytes: latest.fileSizeBytes || 0,
    fileSizeMB: Math.round(((latest.fileSizeBytes || 0) / (1024 * 1024)) * 10) / 10,
    downloadUrl: latest.downloadUrl,
    apkUrl: latest.downloadUrl,
    releasePageUrl: latest.releasePageUrl || GITHUB_RELEASES_PAGE,
    manifestUrl: RAW_MANIFEST_URL,
    changelog: latest.changelog || [],
    publishedAt: latest.publishedAt || "",
    source: latest.source,
    cached: Boolean(latest.cached),
    offline: Boolean(latest.offline),
    checkedAt: new Date().toISOString(),
  };
}

export async function verifyApkUrl(url) {
  if (!url || !/\.apk(\?|$)/i.test(url)) return { ok: false, status: 0, reason: "URL não aponta para .apk" };
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), 15000);
  try {
    const res = await fetch(url, { method: "HEAD", redirect: "follow", signal: ctrl.signal });
    return {
      ok: res.ok,
      status: res.status,
      finalUrl: res.url,
      contentLength: Number(res.headers.get("content-length")) || 0,
      contentType: res.headers.get("content-type") || "",
    };
  } catch (err) {
    return { ok: false, status: 0, reason: err.message };
  } finally {
    clearTimeout(t);
  }
}

async function cli() {
  const current = process.argv[2] || "";
  const info = await buildAtualizarResponse(current, { force: true });
  const apk = await verifyApkUrl(info.apkUrl);
  console.log("=== Neo Royale — atualizar.js ===");
  console.log(`Repositório:        ${GITHUB_REPO}`);
  console.log(`Fonte:              ${info.source}${info.offline ? " (offline/fallback)" : ""}`);
  console.log(`Última versão:      v${info.latestVersion} (versionCode ${info.versionCode})`);
  if (current) console.log(`Versão instalada:   v${info.currentVersion} -> hasUpdate=${info.hasUpdate}`);
  console.log(`Título:             ${info.title}`);
  console.log(`APK:                ${info.fileName} (${info.fileSizeBytes} bytes, ${info.fileSizeMB} MB)`);
  console.log(`Download direto:    ${info.downloadUrl}`);
  console.log(`Página da Release:  ${info.releasePageUrl}`);
  console.log(`Manifesto raw:      ${info.manifestUrl}`);
  console.log(`Verificação do APK: ${apk.ok ? "OK" : "FALHOU"} (HTTP ${apk.status}${apk.contentLength ? ", " + apk.contentLength + " bytes" : ""}${apk.reason ? ", " + apk.reason : ""})`);
  console.log("Changelog:");
  for (const l of info.changelog) console.log("  - " + l);
  console.log(`Manifesto local:    ${MANIFEST_PATH} ${fs.existsSync(MANIFEST_PATH) ? "(existe)" : "(não gravado)"}`);
  process.exit(apk.ok ? 0 : 2);
}

const isMain = process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href;
if (isMain) {
  cli().catch((err) => {
    console.error("[atualizar] Erro:", err);
    process.exit(1);
  });
}
