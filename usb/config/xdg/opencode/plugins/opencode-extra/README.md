# opencode-extra

Extra themes, animated ASCII art and animated wallpapers for [OpenCode](https://opencode.ai),
in both the **desktop app** and the **terminal UI**. Built only on OpenCode's official
plugin APIs; nothing is patched. Inspired by claude-desktop-extra and
claude-desktop-themes.

Built against OpenCode 2.6.4 (desktop plugin contract 1.22).

## Desktop app

- **Scenes** (Settings › Extra, or `/extra`): Fireflies, Sakura, Star Voyage, Sunset Cloud,
  Terminal, Night Sea (after [claude-desktop-themes](https://github.com/0toshigami/claude-desktop-themes)
  by 0toshigami, MIT, colors used with credit), plus Aurora, ASCII plasma and ASCII rain.
  More come back from `palettes/later/` once these look right.
  - The app's background becomes see-through and shows the animated scene. The sidebar and
    the right panel show the same scene, blurred.
  - **Opacity** sliders for the main area, the sidebar and the right panel (0 turns a region
    off), plus sidebar blur and tint.
  - **Text background**: a backdrop of background color behind text and controls, fading
    out around them, so text stays readable over the scene.
- **Themes follow the scene**: choose **"Extra (follows scene)"** in Settings › Appearance
  once. After that, picking a scene in Extra also sets the app colors. (Plugins cannot switch
  the app theme directly, so the plugin rebuilds that one theme with the scene's colors.)
  Each scene's theme is also listed on its own by name.
- **ASCII art** on the home screen (cat, rocket, EXTRA lettering, waves, stars) with
  animated colors.
- Scenes use the plugin `shaders` capability (GPU shaders).

## Terminal UI

- The same 9 themes (`/themes`, or Ctrl+Shift+T if your terminal reports it).
- ASCII art with animation under the prompt, configured with `/extra`.

## Install (local, until it is published)

```bash
git clone <repo-url> ~/Projects/opencode-extra
cd ~/Projects/opencode-extra && bun install
mkdir -p ~/.config/opencode/plugins
ln -s ~/Projects/opencode-extra ~/.config/opencode/plugins/opencode-extra
```

Then restart OpenCode so its background service rescans plugins:
quit the desktop app, run `opencode-cli service restart` (on Linux:
`/usr/share/opencode/opencode-cli service restart`), and start OpenCode again.

The terminal plugin copies its themes into `~/.config/opencode/themes/` on first start
(restart once more to see them). It never overwrites a theme file it did not write.

## Uninstall

```bash
rm ~/.config/opencode/plugins/opencode-extra
```

Restart OpenCode, then pick another theme in Settings › Appearance (desktop) or `/themes`
(terminal).

## Not possible yet

| Feature | Why |
|---|---|
| Replacing the OpenCode logo | No slot for it; the art is added to the home screen instead |
| Window transparency | No API for it |
| Separate light/dark colors per theme | Palettes are one mode; both schemes use the same colors |

## How it works

- `src/server.ts`: an empty server half. OpenCode only lists a plugin as active, and only
  serves its desktop manifest, when it has one.
- `desktop/plugin.toml` + `desktop/init.js`: the desktop plugin (`AddTheme`, `AddSlot` on
  `home.main`, `AddSettingsPage`, `AddCommand`, and a WGSL shader on the chat area via
  `Shaders.SetWindowShader`). `init.js` and `wallpaper.wgsl` are generated.
- `src/tui.tsx`: the terminal plugin.
- `SPIKE.md`: what was learned about OpenCode's plugin loading, by testing 2.6.4.

## Develop

```bash
bun run build              # palettes + art -> themes/, PALETTES.md, desktop/init.js, desktop/wallpaper.wgsl
bun test                   # themes, art, desktop plugin against a fake host
bun run typecheck:desktop  # desktop plugin against the app's own API types
```

- Desktop code: edit `desktop/plugin.src.js` and `desktop/wallpaper.src.wgsl`, then build.
- Add a theme: add `palettes/<name>.json`, then build. Only palettes you made or whose
  license allows it, with a `credit` field.
- Add art: add an entry to `ARTS` in `src/art.ts`. Every frame needs the same size.

## License

MIT
