use crate::config::Item;
use ratatui::layout::Rect;

pub struct Grid {
    pub cards: Vec<Rect>,
    pub headers: Vec<(String, Rect)>,
    pub height: u16,
}

/// Group names in order of first appearance.
pub fn groups(items: &[Item]) -> Vec<&str> {
    let mut out: Vec<&str> = vec![];
    for it in items {
        if !out.contains(&it.group.as_str()) {
            out.push(&it.group);
        }
    }
    out
}

/// One column per group, wrapping on narrow screens. Coordinates start at 0,0 and may
/// run past the screen: the caller scrolls.
pub fn grid(items: &[Item], width: u16, height: u16) -> Grid {
    let tall = place(items, width, 3);
    if tall.height <= height { tall } else { place(items, width, 1) }
}

fn place(items: &[Item], width: u16, card_h: u16) -> Grid {
    let groups = groups(items);
    let cols = (width / 24).clamp(1, groups.len() as u16);
    let col_w = (width / cols).min(34);
    let left = (width - col_w * cols) / 2;
    let mut g = Grid { cards: vec![Rect::ZERO; items.len()], headers: vec![], height: 0 };
    let (mut top, mut bottom) = (0, 0);
    for (n, name) in groups.iter().enumerate() {
        let col = n as u16 % cols;
        if col == 0 && n > 0 {
            top = bottom + 1;
        }
        let x = left + col * col_w + 1;
        let w = col_w.saturating_sub(2);
        g.headers.push((name.to_string(), Rect::new(x, top, w, 1)));
        let mut y = top + 1;
        for (i, _) in items.iter().enumerate().filter(|(_, it)| it.group == *name) {
            g.cards[i] = Rect::new(x, y, w, card_h);
            y += card_h;
        }
        bottom = bottom.max(y);
    }
    g.height = bottom;
    g
}

/// Nearest enabled card in a direction, favouring the same row or column.
pub fn step(cards: &[Rect], from: usize, (dx, dy): (i32, i32), on: impl Fn(usize) -> bool) -> usize {
    let mid = |r: Rect| (r.x as i32 + r.width as i32 / 2, r.y as i32 * 2 + r.height as i32);
    let (x, y) = mid(cards[from]);
    (0..cards.len())
        .filter(|&i| i != from && on(i))
        .filter_map(|i| {
            let (cx, cy) = mid(cards[i]);
            let (ax, ay) = (cx - x, cy - y);
            let ahead = ax * dx + ay * dy;
            let aside = (ax * dy).abs() + (ay * dx).abs();
            (ahead > 0).then_some((ahead + aside * 3, i))
        })
        .min()
        .map_or(from, |(_, i)| i)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn items() -> Vec<Item> {
        crate::config::parse(include_str!("../menu.toml")).unwrap().items
    }

    #[test]
    fn cards_never_overlap_or_leave_the_width() {
        for w in 1..200 {
            let g = grid(&items(), w, 30);
            for (i, a) in g.cards.iter().enumerate() {
                assert!(a.right() <= w.max(2), "width {w}: {a:?}");
                assert!(g.cards[..i].iter().all(|b| !a.intersects(*b)), "width {w}");
            }
        }
    }

    #[test]
    fn arrows_reach_every_card() {
        for w in [30, 60, 120] {
            let g = grid(&items(), w, 60);
            let (mut seen, mut todo) = (vec![0], vec![0]);
            while let Some(i) = todo.pop() {
                for d in [(0, 1), (0, -1), (1, 0), (-1, 0)] {
                    let n = step(&g.cards, i, d, |_| true);
                    if !seen.contains(&n) {
                        seen.push(n);
                        todo.push(n);
                    }
                }
            }
            assert_eq!(seen.len(), g.cards.len(), "width {w}");
        }
    }
}
