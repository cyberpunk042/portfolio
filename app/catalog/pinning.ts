/**
 * Supply-chain rule for every workflow in the catalogue: third-party actions
 * and reusable workflows must be referenced by a full 40-character commit SHA.
 * Allowed without a SHA: local references ("./...") and Docker images pinned
 * by digest ("docker://...@sha256:...").
 */
const USES = /^\s*(?:-\s+)?uses:\s*["']?([^"'\s#]+)/gm;

export function unpinnedActions(workflowText: string): string[] {
  const bad: string[] = [];
  for (const match of workflowText.matchAll(USES)) {
    const ref = match[1] ?? "";
    if (ref.startsWith("./")) continue;
    if (ref.startsWith("docker://")) {
      if (!/@sha256:[0-9a-f]{64}$/.test(ref)) bad.push(ref);
      continue;
    }
    if (!/@[0-9a-f]{40}$/.test(ref)) bad.push(ref);
  }
  return bad;
}
