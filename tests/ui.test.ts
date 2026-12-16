import { describe, expect, it } from "vitest";
import { formatDate, formatPeriod, UI } from "../app/i18n/ui";

describe("ui formatting", () => {
  it("formats periods deterministically per locale", () => {
    expect(formatPeriod("2023-04", "2026-06", "en")).toBe(
      "Apr 2023 – Jun 2026",
    );
    expect(formatPeriod("2023-04", null, "fr")).toBe("avr. 2023 – Aujourd'hui");
  });

  it("formats dates per locale", () => {
    expect(formatDate("2027-01-05", "en")).toBe("January 5, 2027");
    expect(formatDate("2027-01-05", "fr")).toBe("5 janvier 2027");
    expect(formatDate("2027-03-01", "fr")).toBe("1er mars 2027");
  });

  it("defines twelve months in each locale", () => {
    expect(UI.en.months).toHaveLength(12);
    expect(UI.fr.months).toHaveLength(12);
  });
});
