import { expect, test } from "bun:test"
import { ART_IDS, ARTS, GRADIENTS, findArt, frameAt, frameIndex, lineColor } from "../src/art"

test("art ids are unique and include none", () => {
  expect(new Set(ART_IDS).size).toBe(ART_IDS.length)
  expect(ART_IDS[0]).toBe("none")
})

test.each(ARTS.map((a) => [a.id, a] as const))("%s frames are well-formed", (_id, art) => {
  expect(art.frames.length).toBeGreaterThan(0)
  const height = art.frames[0].length
  for (const frame of art.frames) {
    // Same height and width in every frame, so the layout does not jump while animating.
    expect(frame.length).toBe(height)
    expect(new Set(frame.map((l) => l.length)).size).toBe(1)
    expect(frame[0].length).toBeLessThanOrEqual(40)
  }
  expect(height).toBeLessThanOrEqual(8)
})

test("frameAt wraps around", () => {
  const cat = findArt("cat")!
  expect(frameAt(cat, cat.frames.length)).toEqual(cat.frames[0])
  expect(frameAt(cat, -1)).toEqual(cat.frames[cat.frames.length - 1])
})

test("gradients are hex and lineColor cycles", () => {
  for (const g of Object.values(GRADIENTS)) for (const c of g) expect(c).toMatch(/^#[0-9a-f]{6}$/)
  const g = GRADIENTS.ocean
  expect(lineColor(g, 0, g.length)).toBe(g[0])
})

test("frameIndex follows each art's fps", () => {
  const cat = findArt("cat")!
  expect(frameIndex(cat, 0)).toBe(0)
  expect(frameIndex(cat, 1000)).toBe(cat.fps)
})
