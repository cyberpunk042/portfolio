/**
 * Just enough of HCL's native syntax to list a Terraform configuration's
 * top-level blocks: `resource "type" "name"`, `data "type" "name"` and
 * `module "name"` with its `source`.
 *
 * Why not a library: the one maintained HCL parser for Node is the
 * WebAssembly build shipped by CDKTF, which HashiCorp has deprecated. Why
 * not line regexes: a brace, a `resource "…"` or a `#` inside a string, a
 * template interpolation, a heredoc or a comment would mislead them. This
 * lexer knows those constructs (HCL native syntax specification: comments,
 * quoted templates with `${…}`/`%{…}` and their `$${`/`%%{` escapes,
 * heredocs `<<EOT`/`<<-EOT`) and only counts braces outside them.
 *
 * Everything else (expressions, meta-arguments, dynamic blocks) is skipped:
 * the inventory shows what a configuration declares, not how many instances
 * `count` or `for_each` will create.
 */

export type BlockKind = "resource" | "data" | "module";

export interface TerraformBlock {
  kind: BlockKind;
  /** Resource or data source type; empty for modules. */
  type: string;
  name: string;
  /** Literal `source` of a module call; undefined for other blocks. */
  source?: string;
}

type Token =
  | { t: "ident"; v: string }
  | { t: "string"; v: string | null }
  | { t: "{" | "}" | "=" | "nl" | "other" };

class HclSyntaxError extends Error {}

function isIdentStart(c: string): boolean {
  return /[A-Za-z_]/.test(c);
}
function isIdent(c: string): boolean {
  return /[A-Za-z0-9_-]/.test(c);
}

/**
 * Index just after the `}` closing a template interpolation or directive
 * whose body starts at `i` (after `${` or `%{`).
 */
function skipTemplate(src: string, i: number): number {
  let depth = 1;
  while (i < src.length) {
    const c = src[i] as string;
    if (c === '"') {
      i = scanString(src, i).end;
      continue;
    }
    if (c === "{") depth++;
    if (c === "}" && --depth === 0) return i + 1;
    i++;
  }
  throw new HclSyntaxError("unterminated template interpolation");
}

/**
 * A quoted template starting at `i` (the opening quote). `value` is its text
 * when it is a plain literal, null when it interpolates anything.
 */
function scanString(src: string, i: number): { end: number; value: string | null } {
  let j = i + 1;
  let out = "";
  let literal = true;
  while (j < src.length) {
    const c = src[j] as string;
    if (c === "\\") {
      out += src[j + 1] ?? "";
      j += 2;
      continue;
    }
    if (c === '"') return { end: j + 1, value: literal ? out : null };
    if (src.startsWith("$${", j) || src.startsWith("%%{", j)) {
      out += src.slice(j + 1, j + 3);
      j += 3;
      continue;
    }
    if ((c === "$" || c === "%") && src[j + 1] === "{") {
      literal = false;
      j = skipTemplate(src, j + 2);
      continue;
    }
    if (c === "\n") throw new HclSyntaxError("newline in a quoted string");
    out += c;
    j++;
  }
  throw new HclSyntaxError("unterminated string");
}

/** Index of the start of the line after a heredoc's closing marker. */
function skipHeredoc(src: string, i: number): number | null {
  const match = /^<<-?([A-Za-z_][A-Za-z0-9_-]*)\r?\n/.exec(src.slice(i));
  if (!match) return null;
  const marker = match[1] as string;
  let j = i + match[0].length;
  while (j <= src.length) {
    const eol = src.indexOf("\n", j);
    const line = src.slice(j, eol === -1 ? src.length : eol);
    if (line.trim() === marker) return eol === -1 ? src.length : eol;
    if (eol === -1) break;
    j = eol + 1;
  }
  throw new HclSyntaxError(`unterminated heredoc ${marker}`);
}

function tokenize(src: string): Token[] {
  const tokens: Token[] = [];
  let i = 0;
  while (i < src.length) {
    const c = src[i] as string;
    if (c === "\n") {
      tokens.push({ t: "nl" });
      i++;
    } else if (c === " " || c === "\t" || c === "\r") {
      i++;
    } else if (c === "#" || src.startsWith("//", i)) {
      const eol = src.indexOf("\n", i);
      i = eol === -1 ? src.length : eol;
    } else if (src.startsWith("/*", i)) {
      const end = src.indexOf("*/", i + 2);
      if (end === -1) throw new HclSyntaxError("unterminated comment");
      i = end + 2;
    } else if (c === '"') {
      const { end, value } = scanString(src, i);
      tokens.push({ t: "string", v: value });
      i = end;
    } else if (src.startsWith("<<", i)) {
      const end = skipHeredoc(src, i);
      tokens.push({ t: "other" });
      i = end ?? i + 2;
    } else if (c === "{" || c === "}") {
      tokens.push({ t: c });
      i++;
    } else if (c === "=" && src[i + 1] !== "=" && src[i + 1] !== ">") {
      tokens.push({ t: "=" });
      i++;
    } else if (isIdentStart(c)) {
      let j = i + 1;
      while (j < src.length && isIdent(src[j] as string)) j++;
      tokens.push({ t: "ident", v: src.slice(i, j) });
      i = j;
    } else {
      // Operators, numbers, brackets, commas, and the second `=` of `==`/`=>`.
      tokens.push({ t: "other" });
      i += c === "=" ? 2 : 1;
    }
  }
  return tokens;
}

export interface TerraformFile {
  blocks: TerraformBlock[];
  /** True when the file declares `terraform { backend "…" { … } }`: a root module. */
  backend: boolean;
}

/**
 * Top-level resource, data and module blocks of one `.tf` file, in source
 * order, and whether it declares a state backend. Throws on text the lexer cannot follow (an unterminated string,
 * heredoc or comment, or unbalanced braces), so a page never shows an
 * inventory built from a misread file.
 */
export function parseTerraformFile(src: string, file = "<input>"): TerraformFile {
  let tokens: Token[];
  try {
    tokens = tokenize(src);
  } catch (error) {
    throw new Error(`terraform: ${file}: ${(error as Error).message}`, {
      cause: error,
    });
  }
  const blocks: TerraformBlock[] = [];
  let depth = 0;
  let header: Token[] = [];
  let line: Token[] = [];
  let module: TerraformBlock | null = null;
  let topKeyword: string | null = null;
  let backend = false;

  for (const token of tokens) {
    if (token.t === "{") {
      if (depth === 0) {
        const block = blockOf(header);
        if (block) blocks.push(block);
        module = block?.kind === "module" ? block : null;
        const first = header[0];
        topKeyword = first?.t === "ident" ? first.v : null;
      } else if (depth === 1 && topKeyword === "terraform") {
        const [keyword, label] = line;
        if (keyword?.t === "ident" && keyword.v === "backend" && label?.t === "string") backend = true;
      }
      depth++;
      header = [];
      line = [];
      continue;
    }
    if (token.t === "}") {
      depth--;
      if (depth < 0) throw new Error(`terraform: ${file}: unbalanced "}"`);
      if (depth === 0) {
        module = null;
        topKeyword = null;
      }
      header = [];
      line = [];
      continue;
    }
    if (token.t === "nl") {
      if (depth === 1 && module) {
        const [name, eq, value, ...rest] = line;
        if (name?.t === "ident" && name.v === "source" && eq?.t === "=" && value?.t === "string" && rest.length === 0) {
          if (value.v === null) throw new Error(`terraform: ${file}: module "${module.name}" has a non-literal source`);
          module.source = value.v;
        }
      }
      if (depth === 0) header = [];
      line = [];
      continue;
    }
    if (depth === 0) header.push(token);
    line.push(token);
  }
  if (depth !== 0) throw new Error(`terraform: ${file}: unbalanced "{"`);
  return { blocks, backend };
}

function blockOf(header: Token[]): TerraformBlock | null {
  const [keyword, ...labels] = header;
  if (keyword?.t !== "ident") return null;
  const strings = labels.map((l) => (l.t === "string" ? l.v : null));
  if (strings.some((s) => s === null)) return null;
  const [first, second] = strings as string[];
  if ((keyword.v === "resource" || keyword.v === "data") && strings.length === 2) {
    return { kind: keyword.v, type: first as string, name: second as string };
  }
  if (keyword.v === "module" && strings.length === 1) {
    return { kind: "module", type: "", name: first as string };
  }
  return null;
}

/** Resource type → number of blocks of that type, most frequent first. */
export function countByType(blocks: readonly TerraformBlock[]): { type: string; count: number }[] {
  const counts = new Map<string, number>();
  for (const b of blocks) counts.set(b.type, (counts.get(b.type) ?? 0) + 1);
  return [...counts.entries()]
    .map(([type, count]) => ({ type, count }))
    .sort((a, b) => b.count - a.count || a.type.localeCompare(b.type));
}

/** True for a module source that is a directory of this repository. */
export function isLocalSource(source: string): boolean {
  return source.startsWith("./") || source.startsWith("../");
}
