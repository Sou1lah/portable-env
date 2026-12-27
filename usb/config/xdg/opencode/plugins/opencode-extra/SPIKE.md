# Phase 0 spike results (2026-12-21, OpenCode 2.6.4)

All tests ran against `/usr/share/opencode/opencode-cli --standalone` with isolated
`XDG_CONFIG_HOME`/`XDG_DATA_HOME`/`XDG_STATE_HOME`/`OPENCODE_CONFIG_DIR`, so the real
config and the running background service were not touched.

## Verified

| Question | Answer |
|---|---|
| Can a custom theme JSON be used? | Yes. A file in `<config>/themes/*.json` (format `https://opencode.ai/theme.json`, `defs` + `theme` keys) is auto-loaded and paints the TUI. |
| Where is the selected theme stored? | `<config>/opencode/cli.json`, `"theme": { "name": ... }` (2.6.4 migrates the older `<state>/kv.json` there). `"theme"` in `opencode.json` is ignored. |
| How is a local plugin loaded? | A directory in `<config>/plugins/` (a symlink works). `"plugin": [path]` in config is not picked up for TUI, and `opencode plugin add` accepts only npm or Git specs. |
| What module shape? | V2: `export default { id: string, setup(ctx) }`, resolved via the package's `exports["./tui"]`. The v1 `{ id, tui }` shape fails with "Invalid V2 TUI plugin module". |
| What does `ctx` expose? | `ui.{dialog,toast.show,router,panel,tabs,slot}`, `keymap.{layer,dispatch,commands,mode}`, `storage.{store,memory}`, `theme` (read-only tokens), `client.config.{get,update}`, `data.*`, `attention.notify`. |
| Can the plugin switch themes? | Not directly (the V2 `theme` is read-only). It can `keymap.dispatch("theme.switch")` to open the built-in picker (`/themes`). |
| Slots | `app`, `home.footer`, `prompt.footer`, `prompt.footer.status`, `session.panel`, `sidebar.content`, `sidebar.footer`. |

## Not working yet

- A plugin's own `themes/` dir is **not** auto-loaded for a local TUI plugin. The CLI has a
  manifest option ("path to a themes directory or file, relative to the plugin root")
  that looks tied to the `plugin.toml` manifest format. Needs its own spike.

## Desktop app

The plugin resolver also looks for a desktop GUI entry: `exports["./gui-experimental"]`,
`gui-experimental.js/.cjs`, or a `plugin.toml` manifest (format "psychoscript"). So the
desktop has an experimental, official plugin route. Not explored yet.

## Phase 1 findings (2026-12-21)

- Themes copied into `<config>/themes/` while OpenCode runs show up only after a restart.
- `ctx.keymap.layer(() => ({ mode: "global", commands: [...] }))` works when called
  directly in `setup`. The command shows in the Ctrl+P palette with its binding.
- OpenCode already ships nord, catppuccin (mocha), frappe and macchiato, so we don't bundle them.
- Ctrl+Shift+T could not be tested through tmux (it doesn't forward the combination).
  Check it in a real terminal.

## Phase 2 findings: rendering UI from a plugin

- OpenCode compiles `.tsx` plugin files itself (Babel, Solid "universal" preset) and maps
  these imports to its own runtime: `solid-js`, `solid-js/store`, `@opentui/solid`,
  `@opentui/solid/components`, the JSX runtimes, and `@opencode/plugin/tui`. So a plugin
  renders `<box>`/`<text>` with the host renderer, signals and timers included.
- Slots (`ctx.ui.slot({ append, render })`): `app`, `home.footer`, `home.footer.status`,
  `prompt.footer`, `prompt.footer.file`, `prompt.footer.status`, `session.composer.top`,
  `session.panel`, `sidebar.content`, `sidebar.footer`. No slot replaces the home logo.
- `ctx.ui.dialog.select({ title, options: [{ title, value, description }], current })`
  resolves to the chosen value (or undefined on Esc).
- `ctx.storage.store(name, { initial })` returns `[state, update]`, a persisted Solid store
  (namespaced as `plugin.<id>.<name>`); `update(draft => ...)` mutates it.

## Plan changes for Phase 1

1. Ship themes as `themes/*.json` in the package. Install them into `<config>/themes/`
   (a copy from `setup`, or an `opencode-extra install` command) until the
   `plugin.toml` theme key is understood.
2. The Ctrl+Shift+T binding uses `keymap.layer` + `keymap.dispatch("theme.switch")`.
3. Drop the `@opencode-ai/plugin` 1.19.6 types for TUI (they describe v1). Write
   minimal local types for the V2 `ctx` from the dump above.

## Desktop app findings (2026-12-21)

- The desktop app (`/usr/bin/opencode`) is a native Rust app. Its plugins are
  "PsychoScript" folders: `plugin.toml` (contract 1.22) + an `entry` JS/TS module that
  exports `plugin.defineWindow(ctx => ...)`. The app embeds the full API as TypeScript
  declarations; copies are in `desktop/types/`.
- A package exposes its desktop folder with `exports["./gui-experimental"] = "./desktop/plugin.toml"`.
- The background service lists a plugin as active, and serves `/api/plugin/gui?id=<id>`,
  only for plugins it loads; a folder in `<config>/plugins/` is loaded, with its package
  name as id. Plugins load per location (working directory), so query from a project dir.
  Verified on an isolated `opencode-cli serve`: `features: {server, tui, gui}`, active,
  manifest served.
- A running service does not rescan `plugins/` for a new folder; restart it.
- Useful window APIs: `AddTheme` (Settings › Appearance as `<plugin>:<id>`), `AddSlot`
  (`home.main`, `window.overlay`, ...), `AddSettingsPage`, `AddCommand` (with `slash`),
  `services.Store.Value/Memory` (persisted / in-memory, with `Changed` signals),
  `services.Shaders.SetWindowShader("content", ...)` for WGSL passes over a shell region
  (needs the `shaders` capability), `Shaders.Uniforms/SetUniforms` for live parameters.
- The WGSL prelude gives `RuneShaderIn { pos, uv }`, `u_rune { size, pixel_size, scale,
  time, srgb_blend, params }`, `rune_sample(uv)` (the region's pixels) and `rune_param(i)`.
- Not verified in the app UI yet: no screen access, and no WGSL validator installed.
