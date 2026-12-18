import { describe, expect, it } from "vitest";
import { typeSegments } from "../app/components/ResourceInventory";

describe("resource inventory", () => {
  it("lets a Terraform type name wrap after each underscore, losing nothing", () => {
    const type = "google_compute_global_network_endpoint_group";
    const segments = typeSegments(type);
    expect(segments).toEqual([
      "google_",
      "compute_",
      "global_",
      "network_",
      "endpoint_",
      "group",
    ]);
    expect(segments.join("")).toBe(type);
  });

  it("keeps a name without underscores whole", () => {
    expect(typeSegments("module")).toEqual(["module"]);
  });
});
