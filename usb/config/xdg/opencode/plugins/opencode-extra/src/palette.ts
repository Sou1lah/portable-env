// Turns a small palette (about 16 colors) into a full OpenCode theme file.

export type Palette = {
  name: string
  description: string
  credit?: string
  mode: "dark" | "light"
  bg: string
  panel: string
  element: string
  border: string
  fg: string
  muted: string
  primary: string
  secondary: string
  accent: string
  red: string
  yellow: string
  green: string
  blue: string
  purple: string
  cyan: string
}

export type ThemeFile = {
  $schema: string
  theme: Record<string, string>
}

const HEX = /^#[0-9a-f]{6}$/i

function rgb(hex: string): [number, number, number] {
  if (!HEX.test(hex)) throw new Error(`invalid hex color: ${hex}`)
  return [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)) as [number, number, number]
}

/** Blend `fg` over `bg`; `amount` 0 = bg, 1 = fg. */
export function mix(fg: string, bg: string, amount: number): string {
  const a = rgb(fg)
  const b = rgb(bg)
  return "#" + a.map((v, i) => Math.round(v * amount + b[i] * (1 - amount)).toString(16).padStart(2, "0")).join("")
}

/** WCAG 2.1 contrast ratio between two hex colors. */
export function contrast(x: string, y: string): number {
  const lum = (hex: string) => {
    const [r, g, b] = rgb(hex).map((v) => {
      const c = v / 255
      return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
    })
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
  }
  const [hi, lo] = [lum(x), lum(y)].sort((a, b) => b - a)
  return (hi + 0.05) / (lo + 0.05)
}

export function toTheme(p: Palette): ThemeFile {
  const tint = (color: string, amount: number) => mix(color, p.bg, amount)
  const theme: Record<string, string> = {
    primary: p.primary,
    secondary: p.secondary,
    accent: p.accent,
    error: p.red,
    warning: p.yellow,
    success: p.green,
    info: p.blue,
    text: p.fg,
    textMuted: p.muted,
    selectedListItemText: p.bg,
    background: p.bg,
    backgroundPanel: p.panel,
    backgroundElement: p.element,
    backgroundMenu: p.element,
    border: p.border,
    borderActive: p.primary,
    borderSubtle: p.element,
    diffAdded: p.green,
    diffRemoved: p.red,
    diffContext: p.muted,
    diffHunkHeader: p.blue,
    diffHighlightAdded: p.green,
    diffHighlightRemoved: p.red,
    diffAddedBg: tint(p.green, 0.15),
    diffRemovedBg: tint(p.red, 0.15),
    diffContextBg: p.panel,
    diffLineNumber: p.muted,
    diffAddedLineNumberBg: tint(p.green, 0.25),
    diffRemovedLineNumberBg: tint(p.red, 0.25),
    markdownText: p.fg,
    markdownHeading: p.primary,
    markdownLink: p.blue,
    markdownLinkText: p.cyan,
    markdownCode: p.green,
    markdownBlockQuote: p.muted,
    markdownEmph: p.yellow,
    markdownStrong: p.secondary,
    markdownHorizontalRule: p.muted,
    markdownListItem: p.primary,
    markdownListEnumeration: p.cyan,
    markdownImage: p.blue,
    markdownImageText: p.cyan,
    markdownCodeBlock: p.fg,
    syntaxComment: p.muted,
    syntaxKeyword: p.purple,
    syntaxFunction: p.blue,
    syntaxVariable: p.fg,
    syntaxString: p.green,
    syntaxNumber: p.secondary,
    syntaxType: p.yellow,
    syntaxOperator: p.cyan,
    syntaxPunctuation: p.muted,
  }
  for (const [key, value] of Object.entries(theme)) {
    if (!HEX.test(value)) throw new Error(`${p.name}: ${key} is not a hex color: ${value}`)
  }
  return { $schema: "https://opencode.ai/theme.json", theme }
}
