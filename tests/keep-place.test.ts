/**
 * The language switch keeps the reader's place (keepPlace.ts): the place is
 * recorded as a fraction of the span between two ids, so it lands on the
 * same spot when the translated text makes that span longer or shorter.
 */
import { describe, expect, it } from "vitest";
import {
  PLACE_KEY,
  lineFor,
  placeFromState,
  placeOf,
  type Anchor,
} from "../app/components/keepPlace";

const english: Anchor[] = [
  { id: "main", top: 100 },
  { id: "role-a", top: 200 },
  { id: "role-a-title", top: 200 },
  { id: "role-b", top: 600 },
];
/** The same page in French: every span longer. */
const french: Anchor[] = [
  { id: "main", top: 120 },
  { id: "role-a", top: 240 },
  { id: "role-a-title", top: 240 },
  { id: "role-b", top: 840 },
];

describe("placeOf", () => {
  it("is null above the first anchor: the page opens at the top", () => {
    expect(placeOf(english, 99, 1000)).toBeNull();
  });

  it("takes the last anchor passed, and the next anchor further down", () => {
    // role-a and role-a-title share a top: the span runs to role-b.
    expect(placeOf(english, 300, 1000)).toEqual({
      id: "role-a-title",
      fraction: 0.25,
    });
  });

  it("closes the last span with the end of <main>", () => {
    expect(placeOf(english, 800, 1000)).toEqual({
      id: "role-b",
      fraction: 0.5,
    });
  });

  it("keeps the fraction between 0 and 1 below <main>", () => {
    expect(placeOf(english, 1200, 1000)?.fraction).toBe(1);
  });
});

describe("lineFor", () => {
  it("finds the same spot on the translated page", () => {
    const place = placeOf(english, 300, 1000);
    expect(place).not.toBeNull();
    // A quarter of the way from role-a (240) to role-b (840).
    if (place) expect(lineFor(french, place, 1300)).toBe(390);
  });

  it("is null when the page has no such id", () => {
    expect(lineFor(french, { id: "gone", fraction: 0.5 }, 1300)).toBeNull();
  });

  it("goes there and back without drift", () => {
    for (const line of [100, 150, 200, 450, 600, 777, 1000]) {
      const there = placeOf(english, line, 1000);
      if (!there) throw new Error(`no place at ${line}`);
      const frenchLine = lineFor(french, there, 1300);
      if (frenchLine === null) throw new Error("not found");
      const back = placeOf(french, frenchLine, 1300);
      if (!back) throw new Error("no place back");
      expect(lineFor(english, back, 1000)).toBeCloseTo(line, 6);
    }
  });
});

describe("placeFromState", () => {
  it("reads a place from navigation state", () => {
    expect(
      placeFromState({ [PLACE_KEY]: { id: "readme", fraction: 0.4 } }),
    ).toEqual({ id: "readme", fraction: 0.4 });
  });

  it("ignores missing or malformed state", () => {
    expect(placeFromState(null)).toBeNull();
    expect(placeFromState({})).toBeNull();
    expect(placeFromState({ [PLACE_KEY]: { id: 3, fraction: 0 } })).toBeNull();
    expect(
      placeFromState({ [PLACE_KEY]: { id: "a", fraction: Number.NaN } }),
    ).toBeNull();
  });

  it("clamps an out-of-range fraction", () => {
    expect(
      placeFromState({ [PLACE_KEY]: { id: "a", fraction: 7 } })?.fraction,
    ).toBe(1);
  });
});
