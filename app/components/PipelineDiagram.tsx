import type { Locale } from "../content/types";
import { UI } from "../i18n/ui";

interface Node {
  name: string;
  tools: string;
}
interface Stage {
  label: Record<Locale, string>;
  trusted: boolean;
  nodes: Node[];
}

const STAGES: Stage[] = [
  {
    label: {
      en: "Static gates — every event, forks included",
      fr: "Barrières statiques — tous les événements, forks inclus",
    },
    trusted: false,
    nodes: [
      { name: "Secrets", tools: "Gitleaks · TruffleHog" },
      { name: "SAST", tools: "CodeQL · Semgrep" },
      { name: "SCA", tools: "Dependency Review · OSV-Scanner" },
      { name: "Container", tools: "OCI archive · Syft · Trivy · Grype" },
    ],
  },
  {
    label: { en: "Publish", fr: "Publication" },
    trusted: true,
    nodes: [
      {
        name: "Registry",
        tools: "skopeo push by digest · cosign sign + attest",
      },
    ],
  },
  {
    label: { en: "Dynamic testing", fr: "Tests dynamiques" },
    trusted: true,
    nodes: [
      { name: "DAST", tools: "Ephemeral namespace · ZAP Automation Framework" },
    ],
  },
];

/**
 * Pipeline topology as semantic HTML (an ordered list of stages) rather than
 * an image: readable by screen readers, selectable, themeable, zero JS.
 */
export function PipelineDiagram({ locale }: { locale: Locale }) {
  const ui = UI[locale].pipeline;
  return (
    <figure className="pipeline">
      <figcaption className="pipeline__caption">{ui.title}</figcaption>
      <ol className="pipeline__stages">
        {STAGES.map((stage, i) => (
          <li key={stage.label.en} className="pipeline__stage">
            <p className="pipeline__stage-label">
              <span className="pipeline__index">
                {ui.stage} {i + 1}
              </span>{" "}
              {stage.label[locale]}
              {stage.trusted ? (
                <span className="pipeline__trusted"> · {ui.trusted}</span>
              ) : null}
            </p>
            <ul className="pipeline__nodes">
              {stage.nodes.map((node) => (
                <li key={node.name} className="pipeline__node">
                  <strong>{node.name}</strong>
                  <span>{node.tools}</span>
                </li>
              ))}
            </ul>
          </li>
        ))}
        <li className="pipeline__stage pipeline__stage--gate">
          <p className="pipeline__stage-label">
            <span className="pipeline__index">{ui.ciLabel}</span> {ui.gate}
          </p>
          <ul className="pipeline__nodes">
            <li className="pipeline__node">
              <strong>security-gate</strong>
              <span>{ui.gateDetail}</span>
            </li>
          </ul>
        </li>
        <li className="pipeline__stage pipeline__stage--admission">
          <p className="pipeline__stage-label">
            <span className="pipeline__index">{ui.runtimeLabel}</span>{" "}
            {ui.admission}
          </p>
          <ul className="pipeline__nodes">
            <li className="pipeline__node">
              <strong>Kyverno</strong>
              <span>
                signature · SBOM attestation · vuln attestation · digest lock
              </span>
            </li>
          </ul>
        </li>
      </ol>
    </figure>
  );
}
