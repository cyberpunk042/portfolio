import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import {
  buildPolicy,
  inlineScriptHashes,
  policyFromHtml,
  withPolicy,
} from "../scripts/csp";

const sha = (s: string) =>
  `'sha256-${createHash("sha256").update(s).digest("base64")}'`;
const page = `<html><head><meta charSet="utf-8"/><script type="module" src="/a.js"></script></head>
<body><script>window.x=1</script><script type="module">import "/b.js"</script></body></html>`;

describe("csp", () => {
  it("hashes inline scripts only", () => {
    expect(inlineScriptHashes(page)).toEqual(
      [sha("window.x=1"), sha('import "/b.js"')].sort(),
    );
  });

  it("injects the policy right after the charset meta, idempotently", () => {
    const once = withPolicy(page);
    const twice = withPolicy(once);
    expect(twice).toBe(once);
    expect(once.indexOf("Content-Security-Policy")).toBeLessThan(
      once.indexOf("<script"),
    );
    expect(policyFromHtml(once)).toBe(buildPolicy(inlineScriptHashes(page)));
  });

  it("never allows unsafe-inline or unsafe-eval", () => {
    expect(buildPolicy([sha("x")])).not.toMatch(/unsafe/);
  });

  it("refuses to inject when the charset meta is missing", () => {
    expect(() => withPolicy("<html><head></head></html>")).toThrow(/charSet/);
  });
});
