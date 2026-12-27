use crate::{
    config::{Item, Menu, Theme},
    layout::{self, Grid},
    tmux,
};
use ratatui::{
    Frame,
    buffer::Buffer,
    crossterm::event::{KeyCode, KeyEvent, KeyModifiers},
    layout::{Alignment, Margin, Position, Rect},
    style::{Color, Style, Stylize},
    text::{Line, Span, Text},
    widgets::{Block, BorderType, Clear, Paragraph, Widget},
};
use std::time::Duration;
use tachyonfx::{Effect, Interpolation, Motion, fx};
use tui_big_text::{BigText, PixelSize};
use tui_popup::Popup;

struct Palette {
    base: Color,
    surface: Color,
    border: Color,
    overlay: Color,
    text: Color,
    error: Color,
    /// Title wave: middle colour, then the two it drifts towards.
    wave: [Color; 3],
    accents: [Color; 6],
}

const fn rgb(hex: u32) -> Color {
    Color::Rgb((hex >> 16) as u8, (hex >> 8) as u8, hex as u8)
}

const MOCHA: Palette = Palette {
    base: rgb(0x1e1e2e),
    surface: rgb(0x313244),
    border: rgb(0x45475a),
    overlay: rgb(0x6c7086),
    text: rgb(0xcdd6f4),
    error: rgb(0xf38ba8),
    wave: [rgb(0xcba6f7), rgb(0xf5c2e7), rgb(0x89b4fa)],
    accents: [rgb(0xcba6f7), rgb(0xfab387), rgb(0xa6e3a1), rgb(0x89b4fa), rgb(0xf5c2e7), rgb(0x94e2d5)],
};

const CYBERPUNK: Palette = Palette {
    base: rgb(0x0a0614),
    surface: rgb(0x2a1045),
    border: rgb(0x4b2a78),
    overlay: rgb(0x8f7ab8),
    text: rgb(0xe0f0ff),
    error: rgb(0xff3355),
    wave: [rgb(0xfcee0a), rgb(0xff0080), rgb(0x00f0ff)],
    accents: [rgb(0x00f0ff), rgb(0xff2a9d), rgb(0xfcee0a), rgb(0x39ff14), rgb(0xff7a00), rgb(0xbe50ff)],
};

const WHITE: Color = rgb(0xffffff);

/// Cheap repeatable noise.
fn hash(a: u32, b: u32) -> u32 {
    let h = (a.wrapping_mul(73_856_093) ^ b.wrapping_mul(19_349_663)).wrapping_mul(2_654_435_761);
    h ^ (h >> 15)
}

/// Border cells of a rectangle, clockwise from the top left.
fn perimeter(r: Rect) -> Vec<Position> {
    let (x2, y2) = (r.right() - 1, r.bottom() - 1);
    let top = (r.x..x2).map(|x| (x, r.y));
    let right = (r.y..y2).map(|y| (x2, y));
    let bottom = (r.x + 1..=x2).rev().map(|x| (x, y2));
    let left = (r.y + 1..=y2).rev().map(|y| (r.x, y));
    top.chain(right).chain(bottom).chain(left).map(Position::from).collect()
}

fn mix(a: Color, b: Color, t: f32) -> Color {
    let (Color::Rgb(r, g, bl), Color::Rgb(r2, g2, b2)) = (a, b) else { return b };
    let f = |x: u8, y: u8| (x as f32 + (y as f32 - x as f32) * t.clamp(0.0, 1.0)) as u8;
    Color::Rgb(f(r, r2), f(g, g2), f(bl, b2))
}

pub struct App {
    items: Vec<Item>,
    accents: Vec<Color>,
    selected: usize,
    glow: Vec<f32>,
    shown: Vec<f32>,
    filter: String,
    filtering: bool,
    confirm: Option<usize>,
    launching: Option<usize>,
    error: String,
    effects: Vec<(Effect, Rect)>,
    intro: bool,
    cards: Vec<Rect>,
    clock: f32,
    scroll: u16,
    title: String,
    theme: Theme,
    detach: bool,
    pal: &'static Palette,
    /// Status line under the date, as (name, value).
    info: Vec<(String, String)>,
    /// Pick mode: report the chosen command instead of opening a tmux window.
    pick: bool,
    pub picked: Option<String>,
    pub quit: bool,
}

impl App {
    pub fn new(menu: Menu, info: Vec<(String, String)>, pick: bool) -> Self {
        let Menu { title, theme, detach, items } = menu;
        let pal = if theme == Theme::Cyberpunk { &CYBERPUNK } else { &MOCHA };
        let groups = layout::groups(&items);
        let accents = items
            .iter()
            .map(|it| pal.accents[groups.iter().position(|g| *g == it.group).unwrap() % pal.accents.len()])
            .collect();
        let n = items.len();
        App {
            items,
            accents,
            selected: 0,
            glow: vec![0.0; n],
            shown: vec![1.0; n],
            filter: String::new(),
            filtering: false,
            confirm: None,
            launching: None,
            error: String::new(),
            effects: vec![],
            intro: true,
            cards: vec![],
            clock: 0.0,
            scroll: 0,
            title,
            theme,
            detach,
            pal,
            info,
            pick,
            picked: None,
            quit: false,
        }
    }

    fn matches(&self, i: usize) -> bool {
        let it = &self.items[i];
        format!("{} {}", it.group, it.label).to_lowercase().contains(&self.filter.to_lowercase())
    }

    fn target(&self, i: usize) -> f32 {
        (i == self.selected && self.matches(i)) as u8 as f32
    }

    /// True while something moves and needs the full frame rate.
    pub fn moving(&self) -> bool {
        self.intro
            || !self.effects.is_empty()
            || (0..self.items.len()).any(|i| {
                (self.glow[i] - self.target(i)).abs() > 0.02
                    || (self.shown[i] - self.matches(i) as u8 as f32).abs() > 0.02
            })
    }

    pub fn resized(&mut self) {
        self.effects.clear();
        // tmux gives a detached session its real size only once a client shows it.
        if self.clock < 1.5 {
            self.intro = true;
        }
        self.finish_launch();
    }

    fn finish_launch(&mut self) {
        if let Some(i) = self.launching.take() {
            if self.pick {
                self.picked = Some(self.items[i].cmd.clone());
                self.quit = true;
                return;
            }
            self.error = tmux::open(&self.items[i]).err().unwrap_or_default();
        }
    }

    fn launch(&mut self, i: usize) {
        self.selected = i;
        self.error.clear();
        self.confirm = None;
        self.launching = Some(i);
        self.glow[i] = 2.0;
        self.effects = vec![(
            fx::dissolve_to(Style::new().bg(self.pal.base), (320, Interpolation::QuadIn)),
            Rect::ZERO,
        )];
    }

    fn choose(&mut self, i: usize) {
        if self.items[i].confirm {
            self.selected = i;
            self.confirm = Some(i);
        } else {
            self.launch(i);
        }
    }

    pub fn key(&mut self, key: KeyEvent) {
        if self.launching.is_some() {
            return;
        }
        self.effects.clear(); // any key skips the animation
        if key.modifiers.contains(KeyModifiers::CONTROL) {
            self.quit |= key.code == KeyCode::Char('c') && !self.detach;
            if key.code == KeyCode::Char('p') && self.confirm.is_none() {
                self.filtering = true;
            }
            return;
        }
        if let Some(i) = self.confirm.take() {
            match key.code {
                KeyCode::Char('y') | KeyCode::Enter => self.launch(i),
                KeyCode::Char('n') | KeyCode::Esc => {}
                _ => self.confirm = Some(i),
            }
            return;
        }
        let dir = match key.code {
            KeyCode::Up => Some((0, -1)),
            KeyCode::Down => Some((0, 1)),
            KeyCode::Left => Some((-1, 0)),
            KeyCode::Right => Some((1, 0)),
            _ => None,
        };
        if let Some(d) = dir {
            if !self.cards.is_empty() {
                self.selected = layout::step(&self.cards, self.selected, d, |i| self.matches(i));
            }
            return;
        }
        match key.code {
            KeyCode::Enter if self.matches(self.selected) => {
                self.filtering = false;
                self.filter.clear();
                self.choose(self.selected);
            }
            KeyCode::Esc => {
                self.filtering = false;
                self.filter.clear();
            }
            KeyCode::Backspace if self.filtering => {
                self.filter.pop();
            }
            KeyCode::Char(c) if self.filtering => {
                self.filter.push(c);
                if !self.matches(self.selected) {
                    let first = (0..self.items.len()).find(|&i| self.matches(i));
                    self.selected = first.unwrap_or(self.selected);
                }
            }
            KeyCode::Char('/') => self.filtering = true,
            KeyCode::Char('q') if self.detach => self.error = tmux::detach().err().unwrap_or_default(),
            KeyCode::Char('q') => self.quit = true,
            KeyCode::Char(c) => {
                if let Some(i) = self.items.iter().position(|it| it.key == c) {
                    self.choose(i);
                }
            }
            _ => {}
        }
    }

    pub fn draw(&mut self, frame: &mut Frame, dt: Duration) {
        let screen = frame.area();
        let cyber = self.theme == Theme::Cyberpunk;
        let pal = self.pal;
        let framed = cyber && screen.width >= 30 && screen.height >= 12;
        let area = if framed { screen.inner(Margin::new(1, 1)) } else { screen };
        let secs = dt.as_secs_f32();
        self.clock += secs;
        let ease = 1.0 - (-secs * 12.0).exp();
        for i in 0..self.items.len() {
            self.glow[i] += (self.target(i) - self.glow[i]) * ease;
            self.shown[i] += (self.matches(i) as u8 as f32 - self.shown[i]) * ease;
        }

        let buf = frame.buffer_mut();
        buf.set_style(screen, Style::new().bg(pal.base).fg(pal.text));
        if cyber {
            self.rain(buf, area);
        } else {
            self.stars(buf, area);
        }
        if framed {
            self.frame(buf, screen);
        }

        let now = chrono::Local::now();
        let heading = format!("{}  {}", self.title, now.format("%H:%M"));
        let big = area.height >= 22 && area.width as usize >= heading.chars().count() * 4 + 4;
        let title_h = if big { 4 } else { 1 }.min(area.height);
        let title = Rect::new(area.x, area.y + big as u16, area.width, title_h).intersection(area);
        if cyber {
            // Keep the rain out of the text rows.
            let head = Rect::new(area.x, area.y, area.width, title.bottom() + 2 - area.y).intersection(area);
            let foot = Rect::new(area.x, area.bottom().saturating_sub(1), area.width, 1).intersection(area);
            for pos in head.positions().chain(foot.positions()) {
                buf[pos].set_char(' ');
            }
        }
        if big {
            BigText::builder()
                .pixel_size(PixelSize::Quadrant)
                .lines(vec![heading.into()])
                .centered()
                .build()
                .render(title, buf);
        } else {
            Line::from(heading).bold().centered().render(title, buf);
        }
        self.shimmer(buf, title);
        if cyber && big {
            self.glitch(buf, title);
        }
        let date = Rect::new(area.x, title.bottom(), area.width, 1).intersection(area);
        Line::from(now.format("%A %d %B").to_string()).fg(self.pal.overlay).centered().render(date, buf);

        let status = Rect::new(area.x, date.bottom(), area.width, !self.info.is_empty() as u16).intersection(area);
        self.status().centered().render(status, buf);

        let top = date.bottom() + status.height + big as u16;
        let body = Rect::new(area.x, top, area.width, area.bottom().saturating_sub(top + 1));
        let grid = layout::grid(&self.items, body.width, body.height);
        self.scroll_to_selected(&grid, body.height);
        // Centre the grid when there is room to spare.
        let pad = body.height.saturating_sub(grid.height) / 2;
        let scroll = self.scroll;
        let on_screen = |r: Rect| {
            let y = (r.y + pad).checked_sub(scroll)?;
            (y + r.height <= body.height).then(|| Rect { x: body.x + r.x, y: body.y + y, ..r })
        };
        for (n, (name, rect)) in grid.headers.iter().enumerate() {
            if let Some(r) = on_screen(*rect) {
                let style = Style::new().fg(pal.accents[n % pal.accents.len()]).bold();
                let name = name.to_uppercase();
                let name = if cyber { format!("// {name}") } else { name };
                buf.set_stringn(r.x + 1, r.y, name, r.width as usize, style);
            }
        }
        for (i, rect) in grid.cards.iter().enumerate() {
            if let Some(r) = on_screen(*rect) {
                self.card(buf, i, r);
            }
        }
        let foot = Rect::new(area.x, area.bottom().saturating_sub(1), area.width, 1).intersection(area);
        self.footer().centered().render(foot, buf);

        if self.intro {
            self.intro = false;
            let mut sweep = fx::sweep_in(Motion::LeftToRight, 20, 4, self.pal.base, (600, Interpolation::QuadOut));
            sweep.set_area(title);
            self.effects = vec![(sweep, title)];
            for (n, r) in grid.cards.iter().filter_map(|r| on_screen(*r)).enumerate() {
                let fade = fx::fade_from(self.pal.base, self.pal.base, (350, Interpolation::QuadOut));
                self.effects.push((fx::prolong_start(150 + 40 * n as u32, fade), r));
            }
        }
        self.cards = grid.cards;

        let step = tachyonfx::Duration::from_millis(dt.as_millis() as u32);
        for (effect, rect) in &mut self.effects {
            let rect = if rect.is_empty() { screen } else { *rect };
            effect.process(step, buf, rect);
        }
        self.effects.retain(|(e, _)| !e.done());
        if self.launching.is_some() && self.effects.is_empty() {
            self.finish_launch();
            if self.quit {
                // The next program clears the screen; do not flash the menu again.
                buf.reset();
                return;
            }
            self.effects = vec![(fx::coalesce((400, Interpolation::QuadOut)), Rect::ZERO)];
        }

        if let Some(i) = self.confirm {
            let accent = self.accents[i];
            let popup = Popup::new(Text::from(format!("\n  Run {}?  \n\n  y yes    n no  \n", self.items[i].label)))
                .title(Line::from(" Confirm ").fg(accent).bold())
                .border_style(Style::new().fg(accent))
                .style(Style::new().fg(self.pal.text).bg(self.pal.surface));
            frame.render_widget(popup, screen);
        }
    }

    fn scroll_to_selected(&mut self, grid: &Grid, height: u16) {
        let r = grid.cards[self.selected];
        // Reach one row further up so the group name shows with its first card.
        self.scroll = self
            .scroll
            .min(r.y.saturating_sub(1))
            .max(r.bottom().saturating_sub(height))
            .min(grid.height.saturating_sub(height));
    }

    /// Faint twinkling dots behind everything.
    fn stars(&self, buf: &mut Buffer, area: Rect) {
        for pos in area.positions() {
            let h = hash(pos.x as u32, pos.y as u32) >> 8;
            if h.is_multiple_of(53) {
                let glow = (self.clock * 0.9 + (h % 628) as f32 / 100.0).sin() * 0.5 + 0.5;
                buf[pos].set_char('·').set_fg(mix(self.pal.base, self.pal.overlay, glow * 0.7));
            }
        }
    }

    /// Falling columns of dim digits.
    fn rain(&self, buf: &mut Buffer, area: Rect) {
        let span = area.height as f32 + 14.0;
        for x in area.x..area.right() {
            let seed = hash(x as u32, 7);
            if !seed.is_multiple_of(4) {
                continue;
            }
            let speed = 4.0 + (seed >> 8 & 7) as f32;
            let head = (self.clock * speed + (seed >> 4 & 127) as f32) % span;
            let color = self.pal.accents[(seed >> 12 & 1) as usize];
            for y in area.y..area.bottom() {
                let behind = head - (y - area.y) as f32;
                if (0.0..12.0).contains(&behind) {
                    let glyph = b"01<>/|:+"[hash(x as u32, y as u32 + (self.clock * 3.0) as u32) as usize % 8];
                    let glow = 0.34 * (1.0 - behind / 12.0);
                    buf[(x, y)].set_char(glyph as char).set_fg(mix(self.pal.base, color, glow));
                }
            }
        }
    }

    /// Neon frame with colours running around the screen.
    fn frame(&self, buf: &mut Buffer, r: Rect) {
        Block::bordered().border_type(BorderType::Thick).render(r, buf);
        let cells = perimeter(r);
        for (n, pos) in cells.iter().enumerate() {
            let turn = n as f32 / cells.len() as f32 * std::f32::consts::TAU * 2.0;
            let wave = (turn - self.clock * 1.5).sin() * 0.5 + 0.5;
            buf[*pos].set_fg(mix(self.pal.accents[0], self.pal.accents[1], wave));
        }
    }

    /// Every few seconds the title tears sideways for a moment.
    fn glitch(&self, buf: &mut Buffer, area: Rect) {
        let phase = self.clock % 4.0;
        if !(1.2..1.5).contains(&phase) {
            return;
        }
        let tick = (self.clock * 18.0) as u32;
        for y in area.y..area.bottom() {
            let noise = hash(y as u32, tick);
            let shift = noise as usize % 5;
            let row: Vec<_> = (area.x..area.right()).map(|x| buf[(x, y)].clone()).collect();
            for (n, x) in (area.x..area.right()).enumerate() {
                let cell = &mut buf[(x, y)];
                *cell = row[(n + row.len() - 2 + shift) % row.len()].clone();
                if shift != 2 {
                    cell.set_fg(self.pal.accents[(noise >> 8 & 1) as usize]);
                }
            }
        }
    }

    fn status(&self) -> Line<'static> {
        let mut spans = vec![];
        for (n, (name, value)) in self.info.iter().enumerate() {
            if n > 0 {
                spans.push("  ·  ".fg(self.pal.border));
            }
            spans.push(format!("{name} ").fg(self.pal.accents[n % 6]).bold());
            spans.push(value.clone().fg(self.pal.text));
        }
        Line::from(spans)
    }

    /// A colour wave drifting across the title.
    fn shimmer(&self, buf: &mut Buffer, area: Rect) {
        for pos in area.positions() {
            let wave = (pos.x as f32 * 0.09 + pos.y as f32 * 0.2 - self.clock * 1.2).sin();
            let [mid, up, down] = self.pal.wave;
            let color = if wave > 0.0 { mix(mid, up, wave) } else { mix(mid, down, -wave) };
            buf[pos].set_fg(color);
        }
    }

    fn card(&self, buf: &mut Buffer, i: usize, r: Rect) {
        let (it, accent, shown) = (&self.items[i], self.accents[i], self.shown[i]);
        let cyber = self.theme == Theme::Cyberpunk;
        let pulse = 0.8 + 0.2 * (self.clock * 3.0).sin();
        let glow = self.glow[i] * pulse;
        let flash = (self.glow[i] - 1.0).max(0.0);
        let bg = mix(mix(self.pal.base, self.pal.surface, glow), accent, flash);
        let fade = |c: Color| mix(self.pal.base, c, 0.12 + 0.88 * shown);
        let base = Style::new().bg(bg);
        Clear.render(r, buf);
        buf.set_style(r, base);
        let inner = if r.height == 3 {
            let block = Block::bordered()
                .border_type(if cyber { BorderType::Thick } else { BorderType::Rounded })
                .border_style(base.fg(fade(mix(self.pal.border, accent, glow))));
            let inner = block.inner(r);
            block.render(r, buf);
            if cyber && glow > 0.3 {
                // A light runs around the selected card.
                let cells = perimeter(r);
                let head = (self.clock * 28.0) as usize % cells.len();
                for back in 0..12 {
                    let pos = cells[(head + cells.len() - back) % cells.len()];
                    buf[pos].set_fg(mix(accent, WHITE, 1.0 - back as f32 / 12.0));
                }
            }
            inner
        } else {
            r
        };
        let star = if it.confirm { " *" } else { "" };
        let line = Line::from(vec![
            Span::styled(if cyber { format!("[{}]", it.key) } else { format!(" {} ", it.key) }, base.fg(fade(accent)).bold()),
            Span::styled(format!(" {}", it.label), base.fg(fade(mix(self.pal.text, WHITE, glow)))),
            Span::styled(star, base.fg(fade(self.pal.overlay))),
        ]);
        Paragraph::new(line).alignment(Alignment::Left).render(inner, buf);
    }

    fn footer(&self) -> Line<'static> {
        if !self.error.is_empty() {
            return Line::from(self.error.clone()).fg(self.pal.error);
        }
        if self.filtering {
            return Line::from(vec!["/ ".fg(self.pal.wave[0]), self.filter.clone().fg(self.pal.text), "▏".fg(self.pal.wave[0])]);
        }
        let quit = if self.detach { "leave (keeps running)" } else { "quit" };
        Line::from(format!("letter or enter: open   arrows: move   ctrl+p: find   *: asks first   q: {quit}"))
            .fg(self.pal.overlay)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use ratatui::{Terminal, backend::TestBackend};

    fn app() -> App {
        App::new(crate::config::parse(include_str!("../menu.toml")).unwrap(), vec![], false)
    }

    fn frame(app: &mut App, w: u16, h: u16) -> String {
        let mut t = Terminal::new(TestBackend::new(w, h)).unwrap();
        t.draw(|f| app.draw(f, Duration::from_millis(16))).unwrap();
        t.backend().to_string()
    }

    fn press(app: &mut App, c: char) {
        app.key(KeyEvent::from(KeyCode::Char(c)));
    }

    #[test]
    fn draws_at_any_size() {
        for (w, h) in [(1, 1), (5, 3), (20, 8), (24, 24), (80, 24), (120, 40), (250, 70)] {
            for theme in ["mocha", "cyberpunk"] {
                let text = format!("theme = '{theme}'\n{}", include_str!("../menu.toml"));
                let info = vec![("HOST".into(), "test".into())];
                let mut a = App::new(crate::config::parse(&text).unwrap(), info, false);
                for _ in 0..200 {
                    a.clock += 0.05;
                    frame(&mut a, w, h);
                }
                press(&mut a, 'n');
                frame(&mut a, w, h);
            }
        }
    }

    #[test]
    fn selected_card_is_visible_when_scrolling() {
        let mut a = app();
        for i in 0..a.items.len() {
            a.selected = i;
            a.effects.clear();
            a.intro = false;
            assert!(frame(&mut a, 40, 10).contains(&a.items[i].label), "{}", a.items[i].label);
        }
    }

    #[test]
    fn pick_mode_reports_the_command() {
        let mut a = app();
        a.pick = true;
        press(&mut a, 't');
        for _ in 0..60 {
            if !a.quit {
                frame(&mut a, 80, 30);
            }
        }
        assert_eq!(a.picked.as_deref(), Some("btop"));
    }

    #[test]
    fn confirm_and_filter() {
        let mut a = app();
        press(&mut a, 'n');
        assert!(a.confirm.is_some() && a.launching.is_none());
        assert!(frame(&mut a, 120, 36).contains("y yes    n no"));
        press(&mut a, 'n');
        assert!(a.confirm.is_none() && a.launching.is_none());
        press(&mut a, '/');
        "dock".chars().for_each(|c| press(&mut a, c));
        assert_eq!(a.items[a.selected].label, "Docker");
        press(&mut a, 'z');
        a.key(KeyEvent::from(KeyCode::Enter));
        assert!(a.launching.is_none(), "enter must not launch a hidden item");
        a.key(KeyEvent::from(KeyCode::Esc));
        a.key(KeyEvent::new(KeyCode::Char('p'), KeyModifiers::CONTROL));
        assert!(a.filtering && !a.quit, "ctrl+p opens the search");
    }
}
