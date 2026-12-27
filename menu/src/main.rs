mod config;
mod layout;
mod tmux;
mod ui;

use ratatui::{
    Terminal,
    backend::CrosstermBackend,
    crossterm::{
        cursor::{Hide, Show},
        event::{self, DisableFocusChange, EnableFocusChange, Event, KeyEventKind},
        execute,
        terminal::{EnterAlternateScreen, LeaveAlternateScreen, disable_raw_mode, enable_raw_mode},
    },
};
use std::{
    io::{self, Write, stderr, stdout},
    path::Path,
    process::ExitCode,
    time::{Duration, Instant},
};

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let result = match args[..] {
        [] => config::load().and_then(|_| tmux::show_menu(None)),
        ["--focus", client] => tmux::show_menu(Some(client)),
        ["--menu", ref info @ ..] => menu(info),
        ["--pick", file, ref info @ ..] => pick(file, info),
        _ => Err("usage: hub | hub --menu [NAME=VALUE...] | hub --pick FILE [NAME=VALUE...]".into()),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("hub: {e}");
            ExitCode::FAILURE
        }
    }
}

fn menu(info: &[&str]) -> Result<(), String> {
    let items = config::load()?;
    tmux::register()?;
    let mut terminal = ratatui::init();
    let _ = execute!(stdout(), EnableFocusChange);
    let result = run(&mut terminal, &mut ui::App::new(items, parse_info(info), false));
    let _ = execute!(stdout(), DisableFocusChange);
    ratatui::restore();
    result.map_err(|e| e.to_string())
}

/// Show any menu file, then print the chosen command. Fails if nothing was chosen.
fn pick(file: &str, info: &[&str]) -> Result<(), String> {
    let menu = config::load_from(Path::new(file))?;
    let mut app = ui::App::new(menu, parse_info(info), true);
    // Drawn on stderr, so stdout carries only the answer.
    let hook = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |p| {
        let _ = leave();
        hook(p);
    }));
    enable_raw_mode().map_err(|e| e.to_string())?;
    let result = execute!(stderr(), EnterAlternateScreen, EnableFocusChange, Hide)
        .and_then(|_| Terminal::new(CrosstermBackend::new(stderr())))
        .and_then(|mut t| run(&mut t, &mut app));
    let left = leave();
    result.and(left).map_err(|e| e.to_string())?;
    match app.picked {
        Some(cmd) => {
            println!("{cmd}");
            Ok(())
        }
        None => std::process::exit(1),
    }
}

fn parse_info(info: &[&str]) -> Vec<(String, String)> {
    let pairs = info.iter().filter_map(|kv| kv.split_once('='));
    pairs.map(|(k, v)| (k.to_string(), v.to_string())).collect()
}

fn leave() -> io::Result<()> {
    execute!(stderr(), DisableFocusChange, LeaveAlternateScreen, Show)?;
    disable_raw_mode()
}

fn run<W: Write>(terminal: &mut Terminal<CrosstermBackend<W>>, app: &mut ui::App) -> io::Result<()> {
    let mut last = Instant::now();
    let mut focused = true;
    while !app.quit {
        // Capped so animations resume smoothly after an idle wait.
        let dt = last.elapsed().min(Duration::from_millis(50));
        last = Instant::now();
        terminal.draw(|f| app.draw(f, dt))?;
        let wait = match (app.moving(), focused) {
            (true, _) => 16,
            (false, true) => 50,
            (false, false) => 1000,
        };
        if event::poll(Duration::from_millis(wait))? {
            match event::read()? {
                Event::Key(k) if k.kind == KeyEventKind::Press => app.key(k),
                Event::Resize(..) => app.resized(),
                Event::FocusGained => focused = true,
                Event::FocusLost => focused = false,
                _ => {}
            }
        }
    }
    Ok(())
}
