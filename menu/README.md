# hub

Animated personal menu: Ratatui draws it, tmux runs what you pick.

- `hub` opens or rejoins the menu from any terminal. `prefix + h` returns to it.
- Edit `menu.toml` to change items, then quit the menu (`q`) and run `hub` again.
- After changing the code: `cargo test && cargo install --path .`
- Keep this folder in place: the installed program reads `menu.toml` from here.
