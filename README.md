# Wordle for Omarchy

A native [Omarchy](https://omarchy.org/) status bar and popup plugin for playing Wordle directly from your desktop.

![Wordle Preview](preview.png)

## Features

- **Daily NYT Wordle:** Fetches and synchronizes today's official NYT puzzle and solution.
- **Random / Practice Mode:** Play random past Wordles from the archive (2021 to present) with an on-demand refresh button.
- **Adaptive Theming:** Automatically inherits colors from your active Omarchy theme (`colors.toml`) with dynamic luminance-based text contrast.
- **Dual Input:** Full physical keyboard navigation and on-screen virtual keyboard with tactile interaction.
- **Animations:** Letter pop-ins, flip reveals, shake feedback on invalid guesses, and hover highlighting.
- **Persistent State:** Saves in-progress daily games across shell restarts and theme switches.
- **Offline Support:** Includes a bundled 2,309-word official dictionary for offline gameplay.
- **IPC Support:** Toggle or summon the game via `omarchy-shell akshad.wordle toggle`.

## Installation

Clone the repository into your Omarchy plugins directory:

```bash
git clone https://github.com/Akshad135/wordle.git ~/.config/omarchy/plugins/akshad.wordle
```

Add `akshad.wordle` to your status bar in `~/.config/omarchy/shell.json`:

```jsonc
{
  "bar": {
    "sections": {
      "right": [
        // ...
        "akshad.wordle"
      ]
    }
  }
}
```

Restart the shell to load the widget:

```bash
omarchy restart shell
```

## How to Play

- Click the **W** icon in the bar or bind a key to `omarchy-shell akshad.wordle toggle`.
- **Daily:** Plays today's official NYT puzzle.
- **Random:** Plays archived puzzles from past dates with a refresh button (`󰑐`) to roll a new word anytime.
- **Controls:**
  - `A-Z`: Type letters
  - `Enter`: Submit guess
  - `Backspace`: Delete letter
  - `Escape`: Close popup

## Security & Architecture

- **Network:** HTTPS only (`https://www.nytimes.com/svc/wordle/v2/`), timeout-bounded, zero telemetry.
- **Execution:** Structured argument arrays without shell interpolation or privilege elevation.
- **State Storage:** Strictly stored within `~/.local/state/omarchy/wordle-state.json`.

## Testing

Run the test suite:

```bash
node test/logic.test.mjs
```

## License

[MIT](LICENSE) © [Akshad Agrawal](https://github.com/Akshad135)
