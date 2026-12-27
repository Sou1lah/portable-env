// ASCII art shown on OpenCode's home screen. All art here is original.
// Each art is a list of frames; a frame is a list of lines. One frame = static art.

/** `fps` is how many frames per second the art advances when animation is on. */
export type Art = { id: string; title: string; fps: number; frames: string[][] }

const pad = (lines: string[]) => {
  const width = Math.max(...lines.map((l) => l.length))
  return lines.map((l) => l.padEnd(width))
}

const cat: Art = {
  id: "cat",
  title: "Cat (blinks)",
  fps: 2,
  // Eyes open for 3.5 s, closed for 0.5 s.
  frames: [...Array(7).fill("( o.o ) "), "( -.- ) "].map((face) => pad([" /\\_/\\  ", face, " > ^ <  "])),
}

const rocket: Art = {
  id: "rocket",
  title: "Rocket (flame flickers)",
  fps: 6,
  frames: ["  /\\/\\  ", "  \\/\\/  ", "   ||   ", "  \\||/  "].map((flame) =>
    pad(["    /\\    ", "   /  \\   ", "  | () |  ", "  |    |  ", " /|    |\\ ", "/_|____|_\\", `  ${flame}  `]),
  ),
}

const word: Art = {
  id: "extra",
  title: "EXTRA lettering",
  fps: 1,
  frames: [
    pad([
      " _____  __  __ _____  ____      _    ",
      "| ____| \\ \\/ /|_   _||  _ \\    / \\   ",
      "|  _|    \\  /   | |  | |_) |  / _ \\  ",
      "| |___   /  \\   | |  |  _ <  / ___ \\ ",
      "|_____| /_/\\_\\  |_|  |_| \\_\\/_/   \\_\\",
    ]),
  ],
}

const WAVE_WIDTH = 36
const wave: Art = {
  id: "wave",
  title: "Rolling waves",
  fps: 8,
  frames: Array.from({ length: 12 }, (_, t) => {
    const row = (offset: number, chars: string) =>
      Array.from({ length: WAVE_WIDTH }, (_, x) => {
        const v = Math.sin(((x + t + offset) / 12) * 2 * Math.PI)
        return chars[Math.min(chars.length - 1, Math.floor(((v + 1) / 2) * chars.length))]
      }).join("")
    return [row(0, "_.-~^"), row(3, "_,-~'"), row(6, "_.-~*")]
  }),
}

// Deterministic twinkle so frames are the same on every run.
const STAR_WIDTH = 34
const stars: Art = {
  id: "stars",
  title: "Twinkling stars",
  fps: 3,
  frames: Array.from({ length: 6 }, (_, t) =>
    Array.from({ length: 4 }, (_, y) =>
      Array.from({ length: STAR_WIDTH }, (_, x) => {
        const seed = (x * 73 + y * 151) % 97
        if (seed % 9 !== 0) return " "
        return ".+*+"[(seed + t) % 4]
      }).join(""),
    ),
  ),
}

export const ARTS: Art[] = [cat, rocket, word, wave, stars]
export const ART_IDS = ["none", ...ARTS.map((a) => a.id)] as const

export function findArt(id: string): Art | undefined {
  return ARTS.find((a) => a.id === id)
}

export function frameAt(art: Art, index: number): string[] {
  return art.frames[((index % art.frames.length) + art.frames.length) % art.frames.length]
}

/** Frame index for an art at `elapsedMs` since the animation started. */
export function frameIndex(art: Art, elapsedMs: number): number {
  return Math.floor((elapsedMs / 1000) * art.fps)
}

// Color cycles used by the shimmer. Each line picks a color offset by its index,
// so the gradient appears to move down the art over time.
export const GRADIENTS: Record<string, string[]> = {
  sunset: ["#ff7a45", "#ff8f70", "#ff6ac1", "#c3a6ff", "#82aaff", "#c3a6ff", "#ff6ac1", "#ff8f70"],
  ocean: ["#2dd4bf", "#67e8f9", "#60a5fa", "#a78bfa", "#60a5fa", "#67e8f9"],
  forest: ["#9ccc65", "#7fc8a9", "#e6c86e", "#d4a373", "#e6c86e", "#7fc8a9"],
  rainbow: ["#ff5f7e", "#ffb86c", "#ffd479", "#7cf2c9", "#82aaff", "#c3a6ff"],
}

export function lineColor(gradient: string[], line: number, tick: number): string {
  return gradient[(line + tick) % gradient.length]
}
