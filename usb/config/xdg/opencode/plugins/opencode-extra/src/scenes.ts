// Animated wallpaper scenes for the desktop plugin. Each scene is a sky gradient plus up to
// two animated layers, all drawn by desktop/wallpaper.wgsl. Every scene has a color theme
// with the same id in palettes/. More scenes can come back from git history once these
// nine look right. The looks follow claude-desktop-themes by 0toshigami (MIT); the drawing is our own.

/** Layer kinds; the numbers are the shader's `kind` values. */
export const LAYER = {
  none: 0,
  stars: 1,
  snow: 2,
  rain: 3,
  petals: 4,
  fireflies: 5,
  bubbles: 6,
  lanterns: 7,
  ripples: 8,
  scanlines: 9,
  paper: 10,
  clouds: 11,
  wave: 12,
  shootingStars: 13,
  lightRays: 14,
  aurora: 15,
  asciiPlasma: 16,
  asciiRain: 17,
  moon: 18,
} as const

export type Layer = { kind: keyof typeof LAYER; color: string; size?: number; speed?: number; density?: number }

export type Scene = {
  id: string
  title: string
  /** Sky: three color stops, top to bottom (linear) or center to edge (radial). */
  sky: [string, string, string]
  /** Radial sky center in 0..1 window coordinates; omit for a vertical gradient. */
  center?: [number, number]
  layers: Layer[]
  /** The frosted sidebar's tint and how much of it covers the blurred scene (0..1). */
  glass: [string, number]
}

export const SCENES: Scene[] = [
  { id: "fireflies", title: "Fireflies", sky: ["#1b3522", "#0c1710", "#070c09"], center: [0.5, 1.1], glass: ["#0e1a12", 0.65],
    layers: [{ kind: "fireflies", color: "#d8e86a", density: 1 }] },
  { id: "star-voyage", title: "Star Voyage", sky: ["#2a1a52", "#120d2e", "#08061a"], center: [0.85, 0.2], glass: ["#100c28", 0.6],
    layers: [{ kind: "stars", color: "#e6ecff", density: 1.2 }, { kind: "shootingStars", color: "#ff6fb5" }] },
  { id: "sunset-cloud", title: "Sunset Cloud", sky: ["#2b2030", "#3b2638", "#6a3440"], glass: ["#2b2030", 0.6],
    layers: [{ kind: "clouds", color: "#f7e8e2", speed: 0.6 }] },
  { id: "sakura", title: "Sakura", sky: ["#fff4f6", "#ffe9ef", "#ffdbe6"], glass: ["#fff4f6", 0.6],
    layers: [{ kind: "petals", color: "#f4a6bd" }] },
  { id: "terminal", title: "Terminal", sky: ["#0a110c", "#0c170f", "#0a110c"], glass: ["#0a110c", 0.7],
    layers: [{ kind: "scanlines", color: "#000000" }, { kind: "asciiRain", color: "#39e87a", density: 0.5 }] },
  { id: "night-sea", title: "Night Sea", sky: ["#0f1a2c", "#13213a", "#0f1a2c"], glass: ["#1e304e", 0.55],
    layers: [{ kind: "stars", color: "#dce6fa", density: 0.8 }, { kind: "wave", color: "#5aaeff" }] },
  { id: "aurora", title: "Aurora", sky: ["#0b1020", "#101830", "#0b1020"], glass: ["#0b1020", 0.6],
    layers: [{ kind: "aurora", color: "#5cc8b8" }, { kind: "stars", color: "#dce6fa", density: 0.6 }] },
  { id: "ascii-plasma", title: "ASCII plasma", sky: ["#120d1f", "#1a1230", "#120d1f"], glass: ["#120d1f", 0.6],
    layers: [{ kind: "asciiPlasma", color: "#ff6ac1" }] },
  { id: "ascii-rain", title: "ASCII rain", sky: ["#05080a", "#0a1210", "#05080a"], glass: ["#05080a", 0.65],
    layers: [{ kind: "asciiRain", color: "#39e87a" }] },
]

const HEX = /^#[0-9a-f]{6}$/i

function rgb(hex: string): number[] {
  if (!HEX.test(hex)) throw new Error(`invalid hex color: ${hex}`)
  return [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255)
}

/**
 * Packs a scene into the shader's parameters 5..40 (see desktop/wallpaper.src.wgsl):
 * sky type, center, three stops, two layers of 7 floats, glass color and amount.
 */
export function sceneParams(s: Scene): number[] {
  const layer = (l?: Layer) =>
    l ? [LAYER[l.kind], ...rgb(l.color), l.size ?? 1, l.speed ?? 1, l.density ?? 1] : [0, 0, 0, 0, 1, 1, 1]
  return [
    s.center ? 1 : 0,
    ...(s.center ?? [0.5, 0.5]),
    ...rgb(s.sky[0]),
    ...rgb(s.sky[1]),
    ...rgb(s.sky[2]),
    ...layer(s.layers[0]),
    ...layer(s.layers[1]),
    ...rgb(s.glass[0]),
    s.glass[1],
  ]
}
