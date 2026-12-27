// Copies the bundled theme files into OpenCode's config `themes/` directory, which
// OpenCode auto-loads. A plugin's own themes/ dir is not loaded for local TUI plugins
// (see SPIKE.md), so this copy is the install path for now.
import { createHash } from "node:crypto"
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"

export const MANIFEST = "opencode-extra.installed.json"

/** Same lookup order as the OpenCode CLI: OPENCODE_CONFIG_DIR, then XDG, then ~/.config. */
export function configDir(env: Record<string, string | undefined> = process.env): string {
  if (env.OPENCODE_CONFIG_DIR) return env.OPENCODE_CONFIG_DIR
  return join(env.XDG_CONFIG_HOME || join(homedir(), ".config"), "opencode")
}

const sha = (text: string) => createHash("sha256").update(text).digest("hex")

export type InstallResult = { installed: string[]; updated: string[]; skipped: string[] }

/**
 * Writes each bundled theme unless the target holds a file we did not write
 * (a user's own theme with the same name is never overwritten).
 */
export function installThemes(sourceDir: string, targetConfigDir: string): InstallResult {
  const themesDir = join(targetConfigDir, "themes")
  const manifestPath = join(targetConfigDir, MANIFEST)
  const manifest: Record<string, string> = existsSync(manifestPath)
    ? JSON.parse(readFileSync(manifestPath, "utf8"))
    : {}
  const result: InstallResult = { installed: [], updated: [], skipped: [] }
  mkdirSync(themesDir, { recursive: true })

  for (const file of readdirSync(sourceDir).filter((f) => f.endsWith(".json")).sort()) {
    const content = readFileSync(join(sourceDir, file), "utf8")
    const target = join(themesDir, file)
    if (!existsSync(target)) {
      writeFileSync(target, content)
      result.installed.push(file)
    } else {
      const current = readFileSync(target, "utf8")
      if (current === content) {
        // already current
      } else if (manifest[file] === sha(current)) {
        writeFileSync(target, content)
        result.updated.push(file)
      } else {
        result.skipped.push(file)
        continue
      }
    }
    manifest[file] = sha(content)
  }
  writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + "\n")
  return result
}
