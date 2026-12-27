import { describe, expect, test } from "bun:test"
import { readFileSync } from "node:fs"
import { join } from "node:path"
import { readdirSync } from "node:fs"
import { GLYPHS, glyphBits, toDesktopTheme } from "../scripts/build-themes"
import type { Palette } from "../src/palette"
import { LAYER, SCENES, sceneParams } from "../src/scenes"

const root = join(import.meta.dir, "..")

test("glyph bitmaps are 3x5 and encode row-major from the top-left", () => {
  for (const g of GLYPHS) {
    expect(g.length).toBe(5)
    for (const row of g) expect(row).toMatch(/^[.#]{3}$/)
  }
  expect(glyphBits(GLYPHS[0])).toBe(0)
  expect(glyphBits(["#..", "...", "...", "...", "..."])).toBe(1 << 14)
  expect(glyphBits(["...", "...", "...", "...", "..#"])).toBe(1)
})

test("desktop themes use hex colors in both schemes", () => {
  const p: Palette = JSON.parse(readFileSync(join(root, "palettes/night-sea.json"), "utf8"))
  const t = toDesktopTheme(p)
  expect(t.id).toBe("night-sea")
  expect(t.id).toMatch(/^[a-z][a-z0-9-]*$/)
  for (const v of Object.values(t.dark.palette)) expect(v).toMatch(/^#[0-9a-f]{6}$/i)
  expect(t.light).toEqual(t.dark)
})

test("scenes are well-formed and themed scenes have a matching color theme", () => {
  const ids = SCENES.map((sc) => sc.id)
  expect(new Set(ids).size).toBe(ids.length)
  const themes = new Set(readdirSync(join(root, "palettes")).map((f) => f.replace(".json", "")))
  for (const sc of SCENES) {
    // 1 sky type + 2 center + 9 stops + 2 layers x 7 + 3 glass + 1 amount
    expect(sceneParams(sc).length).toBe(30)
    expect(sc.layers.length).toBeLessThanOrEqual(2)
    for (const l of sc.layers) expect(Object.keys(LAYER)).toContain(l.kind)
    for (const v of sceneParams(sc)) expect(Number.isFinite(v)).toBe(true)
  }
  // Every scene has a color theme with its id, and every theme has a scene.
  const themeIds = [...themes].filter((t) => t !== "later").sort()
  expect([...ids].sort()).toEqual(themeIds)
})

// Runs the generated desktop plugin against a fake host to catch runtime errors in
// setup, the slot render, the settings page and the wallpaper wiring.
describe("desktop init.js against a fake host", () => {
  const made: Record<string, any[]> = { themes: [], slots: [], pages: [], commands: [], shaders: [], uniforms: [], toasts: [], withdrawn: [] }
  const signals: Array<() => void> = []
  const store = new Map<string, any>()
  const handles = new Map<string, any>()
  // Like the host, the same name returns the same value handle.
  const value = (name: string, def: any) => {
    if (!handles.has(name)) handles.set(name, makeValue(name, def))
    return handles.get(name)
  }
  const makeValue = (name: string, def: any) => {
    if (!store.has(name)) store.set(name, def)
    const listeners: Array<(v: any) => void> = []
    return {
      Get: () => store.get(name),
      Set: (v: any) => {
        store.set(name, v)
        for (const l of listeners) l(v)
      },
      Version: () => 0,
      Changed: { Connect: (cb: (v: any) => void) => listeners.push(cb) },
    }
  }
  const node = (kind: string) => (...args: any[]) => ({ kind, args })
  const ui = new Proxy({}, { get: (_t, k: string) => node(k) })
  const ctx = {
    services: {
      Store: { Value: value, Memory: value },
      Shaders: {
        Load: (path: string) => (made.shaders.push(path), "shader-1"),
        Create: () => "probe-1",
        Status: () => "ready",
        Uniforms: (v: number[]) => (made.uniforms.push(v), "uniforms-1"),
        SetUniforms: (_id: string, v: number[]) => (made.uniforms.push(v), true),
        SetWindowShader: (target: string, spec: any) => (made.shaders.push({ target, spec }), { Withdraw() {}, Refresh() {} }),
      },
      Layout: { OpenSettings: (id: string) => made.commands.push(`open:${id}`), RegionOpen: () => false, SideWidth: () => 0, PanelSidebar: () => ({}) },
      Console: { Lines: () => [] },
      Toast: { Show: (spec: any) => made.toasts.push(spec) },
      Theme: { Resolve: () => "#ff7a45ff", Current: () => ({ id: "x", name: "X", scheme: "dark" }), Changed: { Connect: (cb: () => void) => signals.push(cb) } },
    },
    AddTheme: (t: any) => (made.themes.push(t), { Withdraw: () => made.withdrawn.push(t.id), Refresh() {} }),
    AddSlot: (s: any) => made.slots.push(s),
    AddSettingsPage: (p: any) => made.pages.push(p),
    AddCommand: (c: any) => made.commands.push(c),
  }
  const timers: Array<() => void> = []
  const mod = { exports: undefined as any }
  const host = {
    "@opencode/plugin": { defineWindow: (setup: any) => ({ setup }) },
    "@opencode/ui": ui,
  } as Record<string, any>
  const source = readFileSync(join(root, "desktop/init.js"), "utf8")
  new Function("require", "module", "setInterval", "task", source)(
    (id: string) => host[id],
    mod,
    (fn: () => void) => timers.push(fn),
    { delay: (_s: number, fn: () => void) => timers.push(fn) },
  )
  mod.exports.setup(ctx)

  test("registers every theme, the art slot, the settings page and the command", () => {
    const palettes = readFileSync(join(root, "PALETTES.md"), "utf8").match(/^\| `/gm)!.length
    // Every palette, plus "Extra (follows scene)".
    expect(made.themes.length).toBe(palettes + 1)
    expect(made.themes.at(-1).id).toBe("extra")
    expect(made.slots.map((s) => s.at)).toEqual(["home.main"])
    expect(made.pages.map((p) => p.id)).toEqual(["extra"])
    const cmd = made.commands.find((c) => c.id === "settings")
    expect(cmd.slash.name).toBe("extra")
    cmd.run()
    expect(made.commands).toContain("open:extra")
  })

  test("the art slot renders the cat and animates", () => {
    const slot = made.slots[0]
    const first = slot.render({ reducedMotion: false }, {})
    expect(first.kind).toBe("col")
    expect(first.args[1].map((n: any) => n.args[0])).toEqual([" /\\_/\\  ", "( o.o ) ", " > ^ <  "])
    store.set("elapsed", 3600) // cat blink frame (fps 2, frame 7)
    const later = slot.render({ reducedMotion: false }, {})
    expect(later.args[1][1].args[0]).toBe("( -.- ) ")
    expect(slot.render({ reducedMotion: true }, {}).args[1][1].args[0]).toBe("( o.o ) ")
    store.set("art", "none")
    expect(slot.render({ reducedMotion: false }, {})).toBeNull()
    store.set("art", "cat")
  })

  test("the settings page renders", () => {
    const page = made.pages[0].render({}, {})
    expect(page.kind).toBe("col")
    for (const label of ["Main area", "Sidebar", "Right panel", "Text background"]) expect(JSON.stringify(page)).toContain(label)
  })

  test("picking a scene draws it in all three regions and the follow theme takes its colors", () => {
    // Compiled up front for diagnostics, but nothing attached while the scene is off.
    expect(made.shaders).toEqual(["wallpaper.wgsl"])
    const page = made.pages[0].render({}, {})
    const findSelect = (n: any): any => (n?.kind === "select" ? n : (n?.args ?? []).flat().map(findSelect).find(Boolean))
    findSelect(page).args[0].onChange({ value: "night-sea" })
    expect(store.get("scene")).toBe("night-sea")
    // One pass over the whole window; the shader tells the regions apart.
    expect(made.shaders.slice(1).map((x: any) => x.target)).toEqual(["window"])
    const u = made.uniforms.at(-1)!
    expect(u.length).toBe(46)
    expect(u.slice(0, 3)).toEqual([1, 0.9, 0.9]) // main, sidebar, right panel opacity
    expect(u[43]).toBe(18) // blur radius
    expect(u[45]).toBe(0) // right panel closed
    // The follow theme was replaced with Night Sea's colors.
    expect(made.withdrawn).toContain("extra")
    const follow = made.themes.at(-1)
    expect(follow.id).toBe("extra")
    expect(follow.dark).toEqual(made.themes.find((t: any) => t.id === "night-sea").dark)
    expect(made.toasts.at(-1).title).toBe("Let the theme follow the scene")
    // Changing an opacity updates the live uniforms without re-attaching.
    const before = made.shaders.length
    ctx.services.Store.Value("opacitySidebar", 0.9).Set(0)
    expect(made.shaders.length).toBe(before)
    expect(made.uniforms.at(-1)![1]).toBe(0)
    expect(store.get("diag")["attach-window"]).toBe("attached")
  })
})
