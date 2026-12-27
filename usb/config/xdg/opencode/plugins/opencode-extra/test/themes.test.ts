import { describe, expect, test } from "bun:test"
import { mkdtempSync, readFileSync, readdirSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { build } from "../scripts/build-themes"
import { configDir, installThemes } from "../src/install"
import { contrast, mix, toTheme, type Palette } from "../src/palette"

const root = join(import.meta.dir, "..")
const palettes: Palette[] = readdirSync(join(root, "palettes"))
  .filter((f) => f.endsWith(".json"))
  .sort()
  .map((f) => JSON.parse(readFileSync(join(root, "palettes", f), "utf8")))

// Color keys OpenCode's TUI theme exposes, read from the installed plugin SDK types.
const sdkKeys = (() => {
  const dts = readFileSync(join(root, "node_modules/@opencode-ai/plugin/dist/tui.d.ts"), "utf8")
  const block = dts.slice(dts.indexOf("export type TuiThemeCurrent"), dts.indexOf("export type TuiTheme ="))
  return [...block.matchAll(/readonly (\w+): RGBA;/g)].map((m) => m[1]).sort()
})()

describe("palette helpers", () => {
  test("mix and contrast", () => {
    expect(mix("#ffffff", "#000000", 0.5)).toBe("#808080")
    expect(contrast("#000000", "#ffffff")).toBeCloseTo(21, 5)
    expect(contrast("#777777", "#777777")).toBeCloseTo(1, 5)
  })
})

describe.each(palettes.map((p) => [p.name, p] as const))("%s", (_name, p) => {
  const theme = toTheme(p).theme
  test("defines every color key OpenCode expects", () => {
    expect(sdkKeys.length).toBeGreaterThan(40)
    expect(Object.keys(theme).sort()).toEqual(sdkKeys)
  })
  test("text is readable (WCAG AA)", () => {
    expect(contrast(p.fg, p.bg)).toBeGreaterThanOrEqual(4.5)
    expect(contrast(p.fg, p.panel)).toBeGreaterThanOrEqual(4.5)
    expect(contrast(p.muted, p.bg)).toBeGreaterThanOrEqual(3)
    // Upstream palettes (with `credit`) keep their official accents, even slightly under 3:1.
    if (p.credit) return
    for (const c of [p.primary, p.red, p.green, p.blue, p.yellow]) expect(contrast(c, p.bg)).toBeGreaterThanOrEqual(3)
  })
})

test("committed themes/ and PALETTES.md match the build", () => {
  for (const [rel, content] of build()) expect(readFileSync(join(root, rel), "utf8")).toBe(content)
})

describe("installThemes", () => {
  const setup = () => {
    const src = mkdtempSync(join(tmpdir(), "oce-src-"))
    const cfg = mkdtempSync(join(tmpdir(), "oce-cfg-"))
    writeFileSync(join(src, "a.json"), "v1")
    return { src, cfg }
  }

  test("installs, then updates its own files", () => {
    const { src, cfg } = setup()
    expect(installThemes(src, cfg).installed).toEqual(["a.json"])
    expect(installThemes(src, cfg)).toEqual({ installed: [], updated: [], skipped: [] })
    writeFileSync(join(src, "a.json"), "v2")
    expect(installThemes(src, cfg).updated).toEqual(["a.json"])
    expect(readFileSync(join(cfg, "themes/a.json"), "utf8")).toBe("v2")
  })

  test("never overwrites a user's own theme", () => {
    const { src, cfg } = setup()
    installThemes(src, cfg)
    writeFileSync(join(cfg, "themes/a.json"), "user edit")
    writeFileSync(join(src, "a.json"), "v2")
    expect(installThemes(src, cfg).skipped).toEqual(["a.json"])
    expect(readFileSync(join(cfg, "themes/a.json"), "utf8")).toBe("user edit")
  })

  test("configDir follows the CLI lookup order", () => {
    expect(configDir({ OPENCODE_CONFIG_DIR: "/x", XDG_CONFIG_HOME: "/y" })).toBe("/x")
    expect(configDir({ XDG_CONFIG_HOME: "/y" })).toBe("/y/opencode")
  })
})
