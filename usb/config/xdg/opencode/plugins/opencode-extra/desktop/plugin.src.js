// opencode-extra for the OpenCode desktop app (window half).
// Source file: `bun run build` turns it into init.js, inlining the themes, scenes, ASCII art
// and gradients. Edit this file, not init.js.
// API: OpenCode plugin contract 1.22, types in desktop/types/ (extracted from the app).
const plugin = require("@opencode/plugin")
const ui = require("@opencode/ui")

/** @type {{ themes: ThemeSpec[], scenes: { id: string, title: string, params: number[] }[], arts: { id: string, title: string, fps: number, frames: string[][] }[], gradients: Record<string, string[]> }} */
const DATA = /*@DATA@*/ null

const TICK_MS = 125

/** "#rrggbb" or "#rrggbbaa" to [r, g, b] in 0..1. */
function rgb(hex) {
  const h = String(hex).replace("#", "")
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16) / 255)
}

function frameAt(art, elapsedMs) {
  const n = art.frames.length
  const index = Math.floor((elapsedMs / 1000) * art.fps)
  return art.frames[((index % n) + n) % n]
}

module.exports = plugin.defineWindow((ctx) => {
  const { Store, Shaders, Layout, Toast, Theme } = ctx.services

  // Diagnostics, saved with the plugin's settings so problems can be read back
  // without seeing the screen. Each entry: step -> "ok", a value, or the error.
  const diag = Store.Value("diag", {})
  const report = {}
  const step = (name, fn) => {
    try {
      const result = fn()
      report[name] = result === undefined ? "ok" : result
    } catch (err) {
      report[name] = "error: " + (err && err.message ? err.message : String(err))
    }
    diag.Set({ ...report, at: new Date().toISOString() })
  }

  step("themes", () => {
    for (const theme of DATA.themes) ctx.AddTheme(theme)
    return `added ${DATA.themes.length}`
  })
  step("current-theme", () => JSON.stringify(Theme.Current()))

  // ---- Home screen ASCII art --------------------------------------------------------------

  const art = Store.Value("art", "cat")
  const artColor = Store.Value("artColor", "sunset")
  const animate = Store.Value("animate", true)
  const elapsed = Store.Memory("elapsed", 0)

  // Drives the art animation. Rendering reads `elapsed`, so each tick redraws the slot.
  const start = Date.now()
  setInterval(() => {
    if (animate.Get() && art.Get() !== "none") elapsed.Set(Date.now() - start)
  }, TICK_MS)

  step("art-slot", () => {
    ctx.AddSlot({
      id: "art",
      at: "home.main",
      render: (view) => {
        const chosen = DATA.arts.find((a) => a.id === art.Get())
        if (!chosen) return null
        const ms = view.reducedMotion || !animate.Get() ? 0 : elapsed.Get()
        const gradient = DATA.gradients[artColor.Get()]
        const shift = Math.floor(ms / 250)
        return ui.col(
          { align: "center", pt: 16, pb: 8 },
          frameAt(chosen, ms).map((line, i) =>
            ui.text(line, {
              key: String(i),
              mono: true,
              noWrap: true,
              color: gradient ? /** @type {HexColor} */ (gradient[(i + shift) % gradient.length]) : "text-weak",
            }),
          ),
        )
      },
    })
  })

  // ---- Scenes: see-through chat area, blurred sidebar and right panel -----------------------

  const scene = Store.Value("scene", "none")
  const opacity = {
    content: Store.Value("opacityMain", 1),
    sidebar: Store.Value("opacitySidebar", 0.9),
    timeline: Store.Value("opacityRight", 0.9),
  }
  const backdrop = Store.Value("backdrop", 0.9)
  const blur = Store.Value("blur", 18)
  const tint = Store.Value("tint", 0.15)

  let shaderId = null
  let uniformsId = null
  let attached = null
  let attachedClock = null
  /** @type {SemanticToken[]} */
  const BACKGROUNDS = ["bg-base", "bg-weak", "bg-strong"]

  // Right panel width in logical px (0 when it is closed), kept current by a poll below.
  let rightWidth = 0
  function measureRight() {
    let w = 0
    try {
      w = Layout.RegionOpen() ? Layout.SideWidth() : 0
    } catch {}
    return Number.isFinite(w) ? w : 0
  }

  // One pass over the whole window; the shader tells the regions apart (see wallpaper.src.wgsl).
  function params(chosen) {
    return [
      opacity.content.Get(),
      opacity.sidebar.Get(),
      opacity.timeline.Get(),
      ...BACKGROUNDS.flatMap((b) => rgb(Theme.Resolve(b))),
      ...chosen.params,
      backdrop.Get(),
      blur.Get(),
      tint.Get(),
      rightWidth,
    ]
  }

  function detach() {
    if (attached) attached.Withdraw()
    attached = null
    attachedClock = null
  }

  function applyScene() {
    const chosen = DATA.scenes.find((s) => s.id === scene.Get())
    const clock = animate.Get()
    if (!chosen || attachedClock !== clock) detach()
    if (!chosen) return
    if (!shaderId) {
      Toast.Show({ title: "opencode-extra", description: "Scenes need the shaders permission for this plugin.", variant: "error" })
      return
    }
    const values = params(chosen)
    if (!uniformsId) uniformsId = Shaders.Uniforms(values)
    else Shaders.SetUniforms(uniformsId, values)
    if (!attached) {
      attached = Shaders.SetWindowShader("window", { shader: shaderId, uniformId: uniformsId, clock, pending: "unshaded", order: 10 })
      attachedClock = clock
      step("attach-window", () => (attached ? "attached" : "null"))
    }
  }

  setInterval(() => {
    const w = measureRight()
    if (w !== rightWidth) {
      rightWidth = w
      step("right-panel", () => ({ width: w }))
      applyScene()
    }
  }, 1000)
  step("layout", () => {
    let sidebar = null
    try {
      sidebar = Layout.PanelSidebar()
    } catch {}
    return { sideWidth: Layout.SideWidth(), regionOpen: Layout.RegionOpen(), panelSidebar: sidebar }
  })

  // Compile once up front; the status lands in the diagnostics.
  step("shader-load", () => {
    shaderId = Shaders.Load("wallpaper.wgsl")
    return String(shaderId)
  })
  let polls = 0
  const poll = setInterval(() => {
    polls += 1
    let status = "none"
    step("shader-status", () => (status = shaderId ? Shaders.Status(shaderId) : "none") + ` after ${polls * 3}s`)
    if (status !== "pending" || polls >= 20) clearInterval(poll)
  }, 3000)
  const recordColors = () => step("colors", () => Object.fromEntries(BACKGROUNDS.map((b) => [b, Theme.Resolve(b)])))
  recordColors()

  // ---- "Extra (follows scene)": a theme that takes the colors of the chosen scene ----------
  // Plugins cannot switch the app's theme, but they can replace a theme they own. With this
  // one selected in Appearance, changing the scene changes the app's colors too.

  const FOLLOW_ID = "extra"
  let followTheme = null
  function applyFollowTheme() {
    const source = DATA.themes.find((t) => t.id === scene.Get()) || DATA.themes[0]
    if (followTheme) followTheme.Withdraw()
    followTheme = ctx.AddTheme({ ...source, id: FOLLOW_ID, name: "Extra (follows scene)" })
    return `follows ${source.id}`
  }
  step("follow-theme", applyFollowTheme)
  const followsScene = () => /(^|:)extra$/.test(String(Theme.Current().id))

  for (const value of [scene, backdrop, blur, tint, animate, ...Object.values(opacity)]) value.Changed.Connect(applyScene)
  Theme.Changed.Connect(() => {
    recordColors()
    applyScene()
  })
  step("scene-apply", () => applyScene())

  function pickScene(id) {
    scene.Set(id)
    step("follow-theme", applyFollowTheme)
    if (id !== "none" && !followsScene()) {
      Toast.Show({
        title: "Let the theme follow the scene",
        description: 'Choose "Extra (follows scene)" in Appearance once. After that, every scene you pick here also sets the app colors.',
        duration: 10000,
        actions: [{ label: "Open Appearance", run: () => Layout.OpenSettings("appearance") }],
      })
    }
  }

  // ---- Settings › Extra ---------------------------------------------------------------------

  const select = (value, options, onPick) =>
    ui.select({ value: value.Get(), options, onChange: (event) => event.value !== undefined && onPick(event.value) })
  const slider = (value, min, max, stepSize) =>
    ui.slider({ value: value.Get(), min, max, step: stepSize, onChange: (e) => e.numberValue !== undefined && value.Set(e.numberValue) })
  const sceneOptions = [{ value: "none", label: "None" }, ...DATA.scenes.map((s) => ({ value: s.id, label: s.title }))]

  step("settings-page", () => {
    ctx.AddSettingsPage({
      id: "extra",
      title: "Extra",
      description: "Animated scenes, themes and ASCII art from opencode-extra.",
      entries: [
        { id: "scene", title: "Scene", keywords: "wallpaper background animated scene blur theme" },
        { id: "opacity-main", title: "Main area opacity", keywords: "transparent opacity chat" },
        { id: "opacity-sidebar", title: "Sidebar opacity", keywords: "transparent opacity blur sidebar" },
        { id: "art", title: "Home screen ASCII art", keywords: "ascii art cat rocket animation" },
      ],
      render: () =>
        ui.col({ gap: 24 }, [
          ui.settingsList({ title: "Scene" }, [
            ui.settingsRow(
              { id: "scene", title: "Scene", description: "An animated background, seen through the app. Select \"Extra (follows scene)\" in Appearance to match colors." },
              select(scene, sceneOptions, pickScene),
            ),
            ui.settingsRow(
              { id: "follow", title: "Theme follows scene", description: followsScene() ? "On: the app colors follow the scene." : "Off: choose \"Extra (follows scene)\" in Appearance." },
              ui.button({ label: "Open Appearance", onPress: () => Layout.OpenSettings("appearance") }),
            ),
          ]),
          ui.settingsList({ title: "Opacity" }, [
            ui.settingsRow({ id: "opacity-main", title: "Main area", description: "How much of the scene shows behind the chat. 0 turns it off." }, slider(opacity.content, 0, 1, 0.05)),
            ui.settingsRow({ id: "opacity-sidebar", title: "Sidebar", description: "The scene, blurred, behind the left sidebar." }, slider(opacity.sidebar, 0, 1, 0.05)),
            ui.settingsRow({ id: "opacity-right", title: "Right panel", description: "The scene, blurred, behind the right-hand panel." }, slider(opacity.timeline, 0, 1, 0.05)),
            ui.settingsRow({ id: "blur", title: "Sidebar blur", description: "Blur radius for the sidebar and right panel." }, slider(blur, 4, 40, 2)),
            ui.settingsRow({ id: "tint", title: "Sidebar tint", description: "How much of the sidebar's own color covers the blurred scene." }, slider(tint, 0, 0.8, 0.05)),
          ]),
          ui.settingsList({ title: "Text" }, [
            ui.settingsRow(
              { id: "backdrop", title: "Text background", description: "A backdrop of background color behind text and controls, fading out around them." },
              slider(backdrop, 0, 1, 0.05),
            ),
          ]),
          ui.settingsList({ title: "Home screen" }, [
            ui.settingsRow(
              { id: "art", title: "ASCII art", description: "Shown on the home screen." },
              select(art, [{ value: "none", label: "None" }, ...DATA.arts.map((a) => ({ value: a.id, label: a.title }))], (v) => art.Set(v)),
            ),
            ui.settingsRow(
              { id: "art-color", title: "Art colors" },
              select(artColor, [{ value: "theme", label: "Theme (static)" }, ...Object.keys(DATA.gradients).map((g) => ({ value: g, label: g }))], (v) => artColor.Set(v)),
            ),
            ui.settingsRow(
              { id: "animate", title: "Animation", description: "Moves the scene and the art. Reduced motion freezes the art." },
              ui.switch({ checked: animate.Get(), onChange: (e) => animate.Set(!!e.checked) }),
            ),
          ]),
        ]),
    })
  })

  step("command", () => {
    ctx.AddCommand({
      id: "settings",
      title: "Extra settings",
      description: "Scenes, themes and ASCII art from opencode-extra",
      keywords: "theme scene wallpaper ascii art animation",
      slash: { name: "extra" },
      run: () => Layout.OpenSettings("extra"),
    })
  })
})
