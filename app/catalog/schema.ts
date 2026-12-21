/**
 * Catalogue contract. Every YAML file under catalog/ is parsed against these
 * schemas at build time; a malformed entry fails the build with the file path
 * and the exact field, never a half-rendered page.
 */
import { z } from "zod";
import { CLOUDS, DISCIPLINES, TIERS } from "./ids";

export { DISCIPLINES, TIERS };
export type { Discipline, Tier } from "./ids";

const localized = z.object({ en: z.string().min(1), fr: z.string().min(1) }).strict();
export type Localized = z.infer<typeof localized>;

/**
 * Word limits of a card summary (UX-17). Summaries are read side by side on
 * the index pages and as the lead of each page; past these lengths the index
 * turns into a wall of text (round-2 audit: 61-164 words made the
 * infrastructure index 5 screens long). French runs about 20 % longer.
 */
export const SUMMARY_MAX_WORDS = { en: 70, fr: 90 } as const;
const words = (text: string) => text.trim().split(/\s+/).length;
const cardSummary = z
  .object({
    en: z
      .string()
      .min(1)
      .refine((s) => words(s) <= SUMMARY_MAX_WORDS.en, {
        error: `at most ${String(SUMMARY_MAX_WORDS.en)} words`,
      }),
    fr: z
      .string()
      .min(1)
      .refine((s) => words(s) <= SUMMARY_MAX_WORDS.fr, {
        error: `at most ${String(SUMMARY_MAX_WORDS.fr)} words`,
      }),
  })
  .strict();

/**
 * Word limits of a card's "why" (the problem the example solves, and for
 * whom), shown above the summary on the index cards: one or two sentences.
 */
export const WHY_MAX_WORDS = { en: 35, fr: 45 } as const;
const cardWhy = z
  .object({
    en: z
      .string()
      .min(1)
      .refine((s) => words(s) <= WHY_MAX_WORDS.en, {
        error: `at most ${String(WHY_MAX_WORDS.en)} words`,
      }),
    fr: z
      .string()
      .min(1)
      .refine((s) => words(s) <= WHY_MAX_WORDS.fr, {
        error: `at most ${String(WHY_MAX_WORDS.fr)} words`,
      }),
  })
  .strict();

export const tiersFileSchema = z
  .object({
    tiers: z
      .array(
        z
          .object({
            id: z.enum(TIERS),
            headcount: z.string().min(1),
            label: localized,
            team: localized,
            summary: localized,
          })
          .strict(),
      )
      .length(TIERS.length),
  })
  .strict();

export const disciplineFileSchema = z
  .object({
    id: z.enum(DISCIPLINES),
    title: localized,
    summary: localized,
    controls: z
      .array(
        z
          .object({ id: z.string().regex(/^[a-z0-9-]+$/), label: localized })
          .strict(),
      )
      .min(1),
  })
  .strict();

export const STATUSES = ["statically-validated", "executed"] as const;
export type Status = (typeof STATUSES)[number];

/**
 * Where an `executed` example shows that it ran: a public GitHub page with
 * the real run's results and links to its workflow runs. Required with
 * `executed` and refused otherwise, so the status never claims more than a
 * reader can check.
 */
const evidence = z
  .url({ protocol: /^https$/, hostname: /^github\.com$/ })
  .optional();
function evidenceMatchesStatus(meta: {
  status: Status;
  evidence?: string | undefined;
}): boolean {
  return (meta.status === "executed") === (meta.evidence !== undefined);
}
const EVIDENCE_RULE = {
  error: "`evidence` is required with status `executed`, and only then",
  path: ["evidence"],
};

/**
 * A stack chip (UX-20). In a YAML flow sequence an unquoted comma ends the
 * item, so "GKE Standard (private, DNS endpoint)" silently became two chips;
 * unbalanced brackets are the trace that split leaves behind.
 */
function balanced(text: string): boolean {
  let depth = 0;
  for (const c of text) {
    if (c === "(" || c === "[") depth++;
    else if (c === ")" || c === "]") depth--;
    if (depth < 0) return false;
  }
  return depth === 0;
}
const stackItem = z
  .string()
  .min(1)
  .refine(balanced, {
    error:
      "unbalanced brackets: quote an item that contains a comma in a [a, b] list",
  });

export const pipelineFileSchema = z
  .object({
    id: z.string().regex(/^[a-z]+-[a-z]+$/),
    discipline: z.enum(DISCIPLINES),
    tier: z.enum(TIERS),
    title: localized,
    summary: cardSummary,
    why: cardWhy,
    platform: z.literal("github-actions"),
    status: z.enum(STATUSES),
    evidence,
    /** Workflows drawn as graphs, in display order (relative paths). */
    entrypoints: z.array(z.string().regex(/^\.github\/workflows\/[\w.-]+\.ya?ml$/)).min(1),
    stack: z.array(stackItem).min(1),
    controls: z.array(z.string()).min(1),
  })
  .strict()
  .refine(evidenceMatchesStatus, EVIDENCE_RULE);

/** catalog/infrastructure/<discipline>/<tier>/catalog.yaml */
export const stackFileSchema = z
  .object({
    id: z.string().regex(/^[a-z]+-[a-z]+$/),
    discipline: z.enum(DISCIPLINES),
    tier: z.enum(TIERS),
    /** Id of the pipeline that deploys to this infrastructure. */
    pipeline: z.string().regex(/^[a-z]+-[a-z]+$/),
    title: localized,
    summary: cardSummary,
    why: cardWhy,
    tool: z.literal("terraform"),
    clouds: z.array(z.enum(CLOUDS)).min(1),
    status: z.enum(STATUSES),
    evidence,
    entrypoints: z.array(z.string().regex(/^\.github\/workflows\/[\w.-]+\.ya?ml$/)).min(1),
    /** Terraform root modules (directories with their own state), in apply order. */
    roots: z.array(z.string().regex(/^[a-z0-9][a-z0-9/_-]*$/)).min(1),
    stack: z.array(stackItem).min(1),
    controls: z.array(z.string()).min(1),
  })
  .strict()
  .refine(evidenceMatchesStatus, EVIDENCE_RULE);

export type TiersFile = z.infer<typeof tiersFileSchema>;
export type StackFile = z.infer<typeof stackFileSchema>;
export type DisciplineFile = z.infer<typeof disciplineFileSchema>;
export type PipelineFile = z.infer<typeof pipelineFileSchema>;

/** Minimal shape of a GitHub Actions workflow that the graph needs. */
export const workflowSchema = z
  .object({
    name: z.string().optional(),
    on: z.unknown(),
    jobs: z.record(
      z.string(),
      z
        .object({
          name: z.string().optional(),
          needs: z.union([z.string(), z.array(z.string())]).optional(),
          if: z.union([z.string(), z.boolean()]).optional(),
          uses: z.string().optional(),
          "runs-on": z.unknown().optional(),
          environment: z.union([z.string(), z.object({ name: z.string() }).loose()]).optional(),
          strategy: z.unknown().optional(),
          steps: z.array(z.unknown()).optional(),
        })
        .loose(),
    ),
  })
  .loose();
export type Workflow = z.infer<typeof workflowSchema>;
