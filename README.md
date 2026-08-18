# 🟩 Wordle for Omarchy

A beautiful, native [Omarchy](https://omarchy.org/) status bar and popup plugin for playing **Wordle** directly from your desktop.

![Wordle Preview](https://raw.githubusercontent.com/Akshad135/omarchy-wordle/main/preview.png)

---

## ✨ Features

- 📅 **Official Daily NYT Wordle:** Automatically fetches and syncs today's official NYT puzzle and solution.
- 🎲 **Random / Archive Mode:** Practice with any past official Wordle from the archives (2021 to present) with the click of a button.
- 🎨 **Adaptive Theme Integration:** Dynamically inherits your active Omarchy theme colors with automatic luminance-based text contrast calculation.
- ⌨️ **Full Keyboard Support:** Play with your physical keyboard or use the on-screen tactile virtual keyboard.
- 💫 **Smooth Animations:** Dynamic tile letter pop-ins, flip reveals, shake-on-error feedback, and interactive key hover states.
- 💾 **State Persistence:** Daily game progress is saved locally across system reboots, theme switches, and shell reloads.
- 📴 **Offline Resilience:** Bundled dictionary fallback allows full offline gameplay when disconnected from the internet.
- ⚡ **IPC Summon Support:** Toggle the game popup anywhere using hotkeys (`omarchy-shell akshad.wordle toggle`).

---

## 📦 Installation

Clone the repository into your Omarchy plugins directory:

```bash
git clone https://github.com/Akshad135/omarchy-wordle.git ~/.config/omarchy/plugins/akshad.wordle
```

Then add `akshad.wordle` to your status bar in `~/.config/omarchy/shell.json`:

```jsonc
{
  "bar": {
    "sections": {
      "right": [
        // ... your existing widgets
        "akshad.wordle"
      ]
    }
  }
}
```

Restart your shell to apply:

```bash
omarchy restart shell
```

---

## 🎮 How to Play

- **Open:** Click the green **W** icon in your status bar or bind a shortcut to `omarchy-shell akshad.wordle toggle`.
- **Modes:**
  - **Daily:** Plays today's official NYT puzzle. Your progress is saved automatically.
  - **Random:** Plays random puzzles from the past archive with a `󰑐` refresh button to roll a new word anytime.
- **Controls:**
  - `A-Z`: Type letters
  - `Enter`: Submit guess (5 letters)
  - `Backspace`: Delete letter
  - `Escape`: Close modal

---

## 🔒 Security & Privacy

- **No telemetry or tracking:** Only connects to official public NYT daily endpoints via read-only requests.
- **Safe process isolation:** Zero shell string interpolations or arbitrary command execution.
- **Local storage only:** Game progress is saved strictly inside `~/.local/state/omarchy/`.

---

## 🧪 Testing

Run pure logic tests:

```bash
node test/logic.test.mjs
```

---

## 📄 License

[MIT](LICENSE) © [Akshad Agrawal](https://github.com/Akshad135)
