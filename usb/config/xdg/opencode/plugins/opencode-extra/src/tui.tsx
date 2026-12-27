// OpenCode 2.6.x V2 TUI plugin: `export default { id, setup(ctx) }`.
// OpenCode compiles .tsx plugins itself and supplies `solid-js` and `@opentui/solid`
// at runtime, so JSX here renders with the host's own renderer (see SPIKE.md).
import { Index, Show, createSignal, onCleanup } from "solid-js"
import { join } from "node:path"
import { ART_IDS, ARTS, GRADIENTS, findArt, frameAt, frameIndex, lineColor } from "./art"
import { configDir, installThemes } from "./install"

// The V2 context has no published types yet, so only the members used here are typed.
type Command = {
  id: string
  title: string
  description?: string
  group?: string
  bind?: string
  palette?: boolean
  slash?: { name: string }
  run: () => void | Promise<void>
}
type Option<V> = { title: string; value: V; description?: string }
type Settings = { art: string; animate: boolean; color: string }
type Ctx = {
  theme: { text: { muted: unknown } }
  ui: {
    toast: { show(input: { message: string; variant?: "info" | "warning" | "error" }): void }
    dialog: { select<V>(input: { title: string; options: Option<V>[]; current?: V }): Promise<V | undefined> }
    slot(input: { append: string; render: () => unknown }): void
  }
  keymap: {
    layer(spec: () => { mode?: string; commands: Command[] }): void
    dispatch(id: string): void
  }
  storage: {
    store<T>(name: string, input: { initial: T }): [T, (update: (draft: T) => void) => unknown]
  }
}

const THEMES_DIR = join(import.meta.dir, "..", "themes")
const DEFAULTS: Settings = { art: "cat", animate: true, color: "sunset" }
const TICK_MS = 125

function Banner(props: { ctx: Ctx; settings: Settings }) {
  const [elapsed, setElapsed] = createSignal(0)
  const start = Date.now()
  const timer = setInterval(() => {
    if (props.settings.animate) setElapsed(Date.now() - start)
  }, TICK_MS)
  onCleanup(() => clearInterval(timer))

  const art = () => findArt(props.settings.art)
  const lines = () => {
    const a = art()
    return a ? frameAt(a, frameIndex(a, elapsed())) : []
  }
  const color = (line: number) => {
    const gradient = GRADIENTS[props.settings.color]
    if (!gradient) return props.ctx.theme.text.muted
    return lineColor(gradient, line, Math.floor(elapsed() / 250))
  }

  return (
    <Show when={art()}>
      <box flexDirection="column" alignItems="center" width="100%" paddingTop={1} flexShrink={0}>
        <Index each={lines()}>{(line, i) => <text fg={color(i)}>{line()}</text>}</Index>
      </box>
    </Show>
  )
}

async function openSettings(ctx: Ctx, settings: Settings, update: (fn: (s: Settings) => void) => unknown) {
  const save = (fn: (s: Settings) => void) => Promise.resolve(update(fn)).catch(() => {})
  const choice = await ctx.ui.dialog.select({
    title: "opencode-extra",
    options: [
      { title: `ASCII art: ${settings.art}`, value: "art" },
      { title: `Animation: ${settings.animate ? "on" : "off"}`, value: "animate" },
      { title: `Art colors: ${settings.color}`, value: "color" },
      { title: "Theme picker", value: "theme", description: "Ctrl+Shift+T" },
    ],
  })
  if (choice === "art") {
    const art = await ctx.ui.dialog.select({
      title: "ASCII art",
      current: settings.art,
      options: ART_IDS.map((id) => ({ value: id, title: id === "none" ? "None" : findArt(id)!.title })),
    })
    if (art) await save((s) => void (s.art = art))
  } else if (choice === "animate") {
    await save((s) => void (s.animate = !s.animate))
  } else if (choice === "color") {
    const color = await ctx.ui.dialog.select({
      title: "Art colors",
      current: settings.color,
      options: [{ value: "theme", title: "Theme (static)" }, ...Object.keys(GRADIENTS).map((g) => ({ value: g, title: g }))],
    })
    if (color) await save((s) => void (s.color = color))
  } else if (choice === "theme") {
    ctx.keymap.dispatch("theme.switch")
  }
}

export default {
  id: "opencode-extra",
  async setup(ctx: Ctx) {
    try {
      const { installed, updated, skipped } = installThemes(THEMES_DIR, configDir())
      if (installed.length || updated.length) {
        ctx.ui.toast.show({
          // OpenCode reads its themes/ dir at startup, so new files show up after a restart.
          message: `opencode-extra: ${installed.length} themes added, ${updated.length} updated. Restart OpenCode, then Ctrl+Shift+T or /themes.`,
          variant: "info",
        })
      }
      if (skipped.length) {
        ctx.ui.toast.show({
          message: `opencode-extra: kept your own ${skipped.join(", ")} (same name as a bundled theme)`,
          variant: "warning",
        })
      }
    } catch (err) {
      ctx.ui.toast.show({
        message: `opencode-extra: theme install failed: ${err instanceof Error ? err.message : String(err)}`,
        variant: "error",
      })
    }

    const [settings, update] = ctx.storage.store<Settings>("settings", { initial: { ...DEFAULTS } })
    // A stored art id from an older version may no longer exist; fall back quietly.
    if (settings.art !== "none" && !ARTS.some((a) => a.id === settings.art)) update((s) => void (s.art = DEFAULTS.art))

    ctx.ui.slot({ append: "home.footer", render: () => <Banner ctx={ctx} settings={settings} /> })

    ctx.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "opencode-extra.theme.switch",
          title: "Theme picker (opencode-extra)",
          description: "Open the theme picker (includes opencode-extra themes)",
          group: "System",
          bind: "ctrl+shift+t",
          palette: true,
          run: () => ctx.keymap.dispatch("theme.switch"),
        },
        {
          id: "opencode-extra.settings",
          title: "opencode-extra settings",
          description: "ASCII art, animation, art colors, theme picker",
          group: "System",
          palette: true,
          slash: { name: "extra" },
          run: () => openSettings(ctx, settings, update),
        },
      ],
    }))
  },
}
