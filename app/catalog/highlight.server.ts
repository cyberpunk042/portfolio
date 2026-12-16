/**
 * Build-time syntax highlighting with starry-night (the engine github.com
 * uses). It emits class names (`pl-*`) rather than inline styles, so the
 * strict CSP (`style-src 'self'`, no 'unsafe-inline') holds.
 */
import { createStarryNight } from "@wooorm/starry-night";
import sourceDockerfile from "@wooorm/starry-night/source.dockerfile";
import sourceHcl from "@wooorm/starry-night/source.hcl";
import sourceIni from "@wooorm/starry-night/source.ini";
import sourceJson from "@wooorm/starry-night/source.json";
import sourcePython from "@wooorm/starry-night/source.python";
import sourceShell from "@wooorm/starry-night/source.shell";
import sourceToml from "@wooorm/starry-night/source.toml";
import sourceYaml from "@wooorm/starry-night/source.yaml";
import textMd from "@wooorm/starry-night/text.md";
import { toHtml } from "hast-util-to-html";
import path from "node:path";

const GRAMMARS = [sourceDockerfile, sourceHcl, sourceIni, sourceJson, sourcePython, sourceShell, sourceToml, sourceYaml, textMd];

/** Fence info string / file extension → TextMate scope. */
const SCOPES: Record<string, string> = {
  yaml: "source.yaml",
  yml: "source.yaml",
  json: "source.json",
  toml: "source.toml",
  sh: "source.shell",
  bash: "source.shell",
  shell: "source.shell",
  py: "source.python",
  python: "source.python",
  dockerfile: "source.dockerfile",
  hcl: "source.hcl",
  tf: "source.hcl",
  terraform: "source.hcl",
  ini: "source.ini",
  cfg: "source.ini",
  md: "text.md",
  markdown: "text.md",
};

let instance: Awaited<ReturnType<typeof createStarryNight>> | undefined;
async function starryNight() {
  instance ??= await createStarryNight(GRAMMARS);
  return instance;
}

export function languageOf(filePath: string): string | undefined {
  const base = path.basename(filePath).toLowerCase();
  if (base === "dockerfile" || base.endsWith(".dockerfile")) return "dockerfile";
  if (base === ".gitleaksignore" || base === ".trivyignore") return undefined;
  const ext = path.extname(base).slice(1);
  return ext in SCOPES ? ext : undefined;
}

function escapeHtml(value: string): string {
  return value.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;");
}

/** Highlighted HTML for `code` (already escaped); plain escaped text when unknown. */
export async function highlight(code: string, language: string | undefined): Promise<string> {
  const scope = language ? SCOPES[language.toLowerCase()] : undefined;
  if (!scope) return escapeHtml(code);
  const sn = await starryNight();
  return toHtml(sn.highlight(code, scope));
}
