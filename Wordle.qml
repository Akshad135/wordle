// Daily NYT Wordle in the Omarchy bar.
//
// A theme-colored "W" in the bar. One interaction: click it and the whole
// game opens as a floating window at the literal center of the screen
// (btop-style). The official NYT answer is fetched once per day from
// https://www.nytimes.com/svc/wordle/v2/<YYYY-MM-DD>.json; when the network
// is down the board stays empty and says so instead of guessing a word.
//
// Root is qs.Ui Panel (same shape as the Tailscale widget); the board lives
// in Game.qml.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Logic.js" as Logic
import "WordleData.js" as Data
import "data/answers.js" as AnswerMod
import "data/guesses.js" as GuessMod

Panel {
  id: root
  moduleName: "akshad135.wordle"
  ipcTarget: "akshad135.wordle"
  manageIpc: false

  // ---------------------------------------------------------------- config

  property color themeGreen: "#538d4e"
  property color themeYellow: "#b59f3b"
  property color themeAbsent: "#292e42"
  property color themeKeyAvailable: Util.alpha(foreground, 0.24)

  FileView {
    id: themeColorsFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme/colors.toml"
    watchChanges: true
    printErrors: false
    onLoaded: root.parseThemeColors(text())
  }

  function parseThemeColors(raw) {
    var lines = String(raw || "").split("\n")
    var g = "", y = "", bg = "", fg = "", mut = "", sel = "", lbg = ""
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^\s*([A-Za-z0-9_-]+)\s*=\s*["']?(#[0-9A-Fa-f]{6})/)
      if (!m) continue
      var k = m[1].toLowerCase()
      var val = m[2]
      if (k === "green") g = val
      else if (k === "yellow") y = val
      else if (k === "background") bg = val
      else if (k === "foreground") fg = val
      else if (k === "muted") mut = val
      else if (k === "selection") sel = val
      else if (k === "lighter_background") lbg = val
    }
    if (g) root.themeGreen = g
    if (y) root.themeYellow = y
    if (sel) root.themeAbsent = sel
    else if (mut) root.themeAbsent = mut
    else if (bg) root.themeAbsent = Qt.lighter(bg, 1.4)
    if (lbg) root.themeKeyAvailable = lbg
    else if (fg) root.themeKeyAvailable = Util.alpha(fg, 0.24)
  }

  function contrastText(c) {
    var r = c.r, g = c.g, b = c.b
    var lum = 0.299 * r + 0.587 * g + 0.114 * b
    return lum > 0.55 ? "#12131a" : "#ffffff"
  }

  readonly property color tileCorrect: themeGreen
  readonly property color tilePresent: themeYellow
  readonly property color tileAbsent: themeAbsent
  readonly property color textOnCorrect: contrastText(tileCorrect)
  readonly property color textOnPresent: contrastText(tilePresent)
  readonly property color tileAbsentText: Util.alpha(foreground, 0.45)
  readonly property color tileEmptyBorder: Util.alpha(foreground, 0.22)

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // Bar geometry from the host contract (qs.Ui.PluginBarApi / BarWidget).
  // The slot stays square so the icon reads the same on left/right bars.
  readonly property bool vertical: bar ? bar.vertical === true : false
  readonly property int barSize: bar && bar.barSize > 0 ? bar.barSize : Style.bar.sizeHorizontal
  property string fixedEdge: "center"

  readonly property real tileSize: Style.space(44)
  readonly property real tileGap: Style.space(4)
  readonly property real keyHeight: Style.space(40)
  readonly property real keyGap: Style.space(4)

  // ------------------------------------------------------------- game state

  property string gameMode: "daily"      // "daily" | "random" | "stats"
  property string solution: ""
  property int puzzleId: 0
  property string printDate: ""
  property string dayKey: ""
  property var rows: []                  // submitted guesses, uppercase
  property var evaluations: []           // parallel arrays of tile states
  property int statusIndex: 0            // next row to fill [0..6]
  property string currentGuess: ""
  property bool finished: false
  property bool lost: false
  property string message: ""            // errors, result announcements
  property string netNotice: ""          // transient connectivity notice

  // Memory stash for Daily mode
  property string dailySolution: ""
  property int dailyPuzzleId: 0
  property string dailyPrintDate: ""
  property string dailyDayKey: ""
  property var dailyRows: []
  property var dailyEvaluations: []
  property int dailyStatusIndex: 0
  property string dailyCurrentGuess: ""
  property bool dailyFinished: false
  property bool dailyLost: false
  property string dailyMessage: ""

  // Post-midnight grace: an unfinished daily game is kept for a few minutes
  // past rollover while the new puzzle is offered via a banner instead of
  // wiping the board. Stateless deadline (midnight + rolloverGraceMs), so a
  // restart after the window hard-refreshes like any other stale day.
  readonly property int rolloverGraceMs: 10 * 60 * 1000
  property bool pendingRollover: false
  property string rolloverNotice: ""

  // Memory stash for Random mode
  property string randomSolution: ""
  property int randomPuzzleId: 0
  property string randomPrintDate: ""
  property var randomRows: []
  property var randomEvaluations: []
  property int randomStatusIndex: 0
  property string randomCurrentGuess: ""
  property bool randomFinished: false
  property bool randomLost: false
  property string randomMessage: ""

  readonly property bool loading: solution === ""
  readonly property bool fetchingRandom: randomFetchProc.running
  readonly property string idLine: {
    if (puzzleId > 0) return "#" + puzzleId
    return gameMode === "random" ? "RANDOM" : ""
  }
  readonly property string statusText: {
    if (message !== "") return message
    if (!loading) return ""
    return netNotice !== "" ? netNotice
      : (gameMode === "random" ? "Loading random word…" : "Loading today's word…")
  }

  // --------------------------------------------------------------- lifecycle

  FileView {
    id: stateFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/wordle-state.json"
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadSavedState(text())
  }

  FileView {
    id: historyFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/wordle-history.json"
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadHistory(text())
  }

  property var history: ({ daily: {}, random: [], summary: {} })
  property bool historyLoaded: false
  property bool stateLoaded: false

  function loadHistory(rawText) {
    root.historyLoaded = true
    try {
      var data = JSON.parse(rawText || "")
      if (data && (data.daily || data.random || data.summary)) {
        if (!data.summary || !data.summary.distributionTotal) {
          data.summary = Logic.computeSummary(data, Logic.dayKey(new Date()))
        }
        root.history = data
      }
    } catch (e) {}
    if (root.stateLoaded) {
      root.ensureDailyRecorded()
    }
  }

  function saveHistory() {
    if (!root.history || !root.historyLoaded) return
    historyFile.setText(JSON.stringify(root.history, null, 2) + "\n")
  }

  function copyToClipboard(str) {
    if (clipProc.running) clipProc.running = false
    clipProc.command = ["wl-copy", String(str || "")]
    clipProc.running = true
  }

  function recordGameFinished(isWin) {
    if (root.solution === "") return
    var entry = {
      date: root.gameMode === "daily" ? (root.dayKey || Logic.dayKey(new Date())) : Logic.dayKey(new Date()),
      mode: root.gameMode,
      id: root.puzzleId,
      solution: root.solution,
      printDate: root.printDate,
      guesses: root.rows.slice(),
      evaluations: root.evaluations.slice(),
      guessesCount: root.statusIndex,
      win: isWin,
      timestamp: Date.now()
    }
    root.history = Logic.recordGame(root.history, entry)
    root.saveHistory()
  }

  function ensureDailyRecorded() {
    if (!root.historyLoaded) return
    var targetDayKey = root.dayKey || Logic.dayKey(new Date())
    var isDailyFinished = root.dailyFinished || (root.gameMode === "daily" && root.finished)
    if (!isDailyFinished) return
    if (!root.history || !root.history.daily || !root.history.daily[targetDayKey]) {
      var evals = (root.dailyEvaluations && root.dailyEvaluations.length > 0) ? root.dailyEvaluations : root.evaluations
      var isWin = !(root.dailyLost || root.lost) && evals.length > 0 && Logic.isWin(evals[evals.length - 1])
      var entry = {
        date: targetDayKey,
        mode: "daily",
        id: root.dailyPuzzleId || root.puzzleId,
        solution: root.dailySolution || root.solution,
        printDate: root.dailyPrintDate || root.printDate,
        guesses: (root.dailyRows || root.rows).slice(),
        evaluations: evals.slice(),
        guessesCount: root.dailyStatusIndex || root.statusIndex,
        win: isWin,
        timestamp: Date.now()
      }
      root.history = Logic.recordGame(root.history, entry)
      root.saveHistory()
    }
  }

  // Clears stashed daily progress. Must run whenever a different day's
  // solution is applied, or yesterday's rows/evaluations/finished flag
  // leak into the new puzzle (stale board or a locked game).
  function resetDailyProgress() {
    root.dailyRows = []
    root.dailyEvaluations = []
    root.dailyStatusIndex = 0
    root.dailyCurrentGuess = ""
    root.dailyFinished = false
    root.dailyLost = false
    root.dailyMessage = ""
  }

  function stashCurrentMode() {
    if (root.gameMode === "daily") {
      root.dailySolution = root.solution
      root.dailyPuzzleId = root.puzzleId
      root.dailyPrintDate = root.printDate
      root.dailyDayKey = root.dayKey
      root.dailyRows = root.rows
      root.dailyEvaluations = root.evaluations
      root.dailyStatusIndex = root.statusIndex
      root.dailyCurrentGuess = root.currentGuess
      root.dailyFinished = root.finished
      root.dailyLost = root.lost
      root.dailyMessage = root.message
    } else if (root.gameMode === "random") {
      root.randomSolution = root.solution
      root.randomPuzzleId = root.puzzleId
      root.randomPrintDate = root.printDate
      root.randomRows = root.rows
      root.randomEvaluations = root.evaluations
      root.randomStatusIndex = root.statusIndex
      root.randomCurrentGuess = root.currentGuess
      root.randomFinished = root.finished
      root.randomLost = root.lost
      root.randomMessage = root.message
    }
  }

  function applyMode(mode) {
    if (mode === "daily") {
      root.solution = root.dailySolution
      root.puzzleId = root.dailyPuzzleId
      root.printDate = root.dailyPrintDate
      root.rows = root.dailyRows
      root.evaluations = root.dailyEvaluations
      root.statusIndex = root.dailyStatusIndex
      root.currentGuess = root.dailyCurrentGuess
      root.finished = root.dailyFinished
      root.lost = root.dailyLost
      root.message = root.dailyMessage
    } else if (mode === "random") {
      root.solution = root.randomSolution
      root.puzzleId = root.randomPuzzleId
      root.printDate = root.randomPrintDate
      root.rows = root.randomRows
      root.evaluations = root.randomEvaluations
      root.statusIndex = root.randomStatusIndex
      root.currentGuess = root.randomCurrentGuess
      root.finished = root.randomFinished
      root.lost = root.randomLost
      root.message = root.randomMessage
    }
  }

  function setMode(mode) {
    if (mode === root.gameMode) return
    root.stashCurrentMode()
    root.gameMode = mode

    if (mode === "daily") {
      root.ensureDailySolution()
      root.applyMode("daily")
    } else if (mode === "random") {
      if (root.randomSolution !== "") {
        root.applyMode("random")
      } else {
        root.fetchRandomGame()
      }
    } else if (mode === "stats") {
      // Game mode is stats, current game remains stashed
    }

    root.saveState()
  }

  function fetchRandomGame() {
    var d = Logic.randomPastDate()
    var key = Logic.dayKey(d)
    root.randomSolution = ""
    root.randomPuzzleId = 0
    root.randomPrintDate = ""
    root.randomRows = []
    root.randomEvaluations = []
    root.randomStatusIndex = 0
    root.randomCurrentGuess = ""
    root.randomFinished = false
    root.randomLost = false
    root.randomMessage = ""
    root.netNotice = ""

    if (root.gameMode === "random") {
      root.applyMode("random")
    }

    if (randomFetchProc.running) randomFetchProc.running = false
    randomFetchProc.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "12", Data.apiUrl(key)]
    randomFetchProc.running = true
  }

  function restartGame() {
    if (root.gameMode === "random") {
      root.fetchRandomGame()
    } else {
      if (root.finished) {
        root.message = "Daily puzzle already finished for today!"
        msgTimer.restart()
      }
    }
  }

  function dailyGraceActive(todayKey) {
    return Date.now() < Logic.parseDateStr(todayKey).getTime() + root.rolloverGraceMs
  }

  // An unfinished game with at least one submitted guess is worth keeping
  // across rollover; a fresh or finished board can be replaced silently.
  function dailyDeferrable(todayKey) {
    if (root.dailyFinished) return false
    if (!root.dailyEvaluations || root.dailyEvaluations.length === 0) return false
    return root.dailyGraceActive(todayKey)
  }

  function markRolloverPending() {
    if (root.pendingRollover) return
    root.pendingRollover = true
    root.rolloverNotice = "New puzzle available — tap to start"
    var remain = Logic.parseDateStr(Logic.dayKey(new Date())).getTime() + root.rolloverGraceMs - Date.now()
    rolloverTimer.interval = Math.max(1000, remain)
    rolloverTimer.restart()
  }

  function clearRolloverPending() {
    if (!root.pendingRollover && root.rolloverNotice === "") return
    root.pendingRollover = false
    root.rolloverNotice = ""
    rolloverTimer.stop()
  }

  // Banner tap / grace expiry: drop the old board and load today's puzzle.
  function acceptDailyRollover() {
    root.clearRolloverPending()
    root.resetDailyProgress()
    root.dailySolution = ""
    root.dailyPuzzleId = 0
    root.dailyPrintDate = ""
    root.dailyDayKey = ""
    root.ensureDailySolution()
    if (root.gameMode === "daily") root.applyMode("daily")
    root.saveState()
  }

  function ensureDailySolution() {
    var key = Logic.dayKey(new Date())
    if (Data.isSettled() && Data.dayKey() === key) {
      if (!Logic.isStaleDaily(root.dailyDayKey, root.dailySolution, key)) {
        root.clearRolloverPending()
        root.dayKey = key
        return
      }
      // The board holds another day's puzzle. Inside the grace window an
      // unfinished game is kept as-is; root.dayKey deliberately stays on the
      // old day so saves and stats keep recording under the right date.
      if (root.dailyDeferrable(key)) {
        root.dayKey = root.dailyDayKey
        root.markRolloverPending()
        return
      }
      root.clearRolloverPending()
      root.resetDailyProgress()
      root.dailySolution = Data.solution()
      root.dailyPuzzleId = Data.id()
      root.dailyDayKey = key
      root.dayKey = key
      if (root.gameMode === "daily" || root.gameMode === "stats") {
        root.applyMode("daily")
      }
      return
    }
    // root.dayKey deliberately stays on the board's day while the fetch is
    // in flight: if it fails (offline across midnight) the user keeps playing
    // the old puzzle, and saves/stats must keep using its real date.
    if (dailyFetchProc.running) return
    root.netNotice = ""
    root.dailyRequestedKey = key
    dailyFetchProc.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "12", Data.apiUrl(key)]
    dailyFetchProc.running = true
  }

  function onDailyFetchDone(ok) {
    if (ok) {
      var parsed = Data.parseFetch(root.dailyFetchedText)
      if (parsed) {
        var newKey = parsed.printDate || root.dailyRequestedKey
        // Decide staleness before the stash is overwritten with the new day.
        // Solution identity is checked too: day-key labels alone can be
        // mislabeled when a fetch spans midnight or fails offline mid-game.
        var stale = Logic.isStaleDaily(root.dailyDayKey, root.dailySolution, newKey)
          || String(root.dailySolution || "") !== parsed.solution
        Data.settle(parsed.solution, parsed.id, newKey)
        if (stale && root.dailyDeferrable(newKey)) {
          // Keep the in-progress older puzzle; stay on its day so stats and
          // saves keep recording under the right date.
          root.dayKey = root.dailyDayKey
          root.markRolloverPending()
          root.saveState()
          return
        }
        root.clearRolloverPending()
        root.dailySolution = parsed.solution
        root.dailyPuzzleId = parsed.id
        root.dailyDayKey = newKey
        root.dayKey = newKey
        if (stale) root.resetDailyProgress()
        if (root.gameMode === "daily" || root.gameMode === "stats") {
          root.applyMode("daily")
        }
        root.saveState()
        return
      }
    }
    // Offline: no bundled fallback. Leave the board empty and say why;
    // reopening the window or an IPC refresh retries the fetch.
    root.netNotice = "Offline — connect to load today's Wordle"
    root.saveState()
  }

  function onRandomFetchDone(ok) {
    if (ok) {
      var parsed = Data.parseFetch(root.randomFetchedText)
      if (parsed) {
        root.randomSolution = parsed.solution
        root.randomPuzzleId = parsed.id
        root.randomPrintDate = parsed.printDate
        root.randomRows = []
        root.randomEvaluations = []
        root.randomStatusIndex = 0
        root.randomCurrentGuess = ""
        root.randomFinished = false
        root.randomLost = false
        root.randomMessage = ""
        if (root.gameMode === "random") {
          root.applyMode("random")
        }
        root.saveState()
        return
      }
    }
    // Offline: no bundled fallback. Leave the slot empty; the reload button
    // retries.
    root.netNotice = "Offline — connect to load a word"
    root.saveState()
  }

  onFullOpenChanged: if (fullOpen && gameMode === "daily") root.ensureDailySolution()

  // Midnight rollover while the window is loaded starts the next day's game
  // without a shell restart.
  SystemClock {
    precision: SystemClock.Minutes
    onDateChanged: root.ensureDailySolution()
  }

  // Grace expiry: the user never tapped the banner, so force the new day.
  Timer {
    id: rolloverTimer
    interval: 600000
    repeat: false
    onTriggered: root.acceptDailyRollover()
  }

  // ---------------------------------------------------------------- guesses

  function typeLetter(ch) {
    if (finished || loading) return
    if (currentGuess.length >= 5) return
    currentGuess += String(ch).toUpperCase()
    message = ""
  }

  function deleteLetter() {
    if (finished || loading) return
    currentGuess = currentGuess.slice(0, -1)
  }

  signal shakeRow(int rowIndex)

  Timer {
    id: msgTimer
    interval: 2000
    repeat: false
    onTriggered: {
      if (!root.finished) root.message = ""
    }
  }

  function submitGuess() {
    if (finished || loading) return
    if (currentGuess.length !== 5) {
      message = "Not enough letters"
      shakeRow(statusIndex)
      msgTimer.restart()
      return
    }
    var word = currentGuess
    if (!Data.isWord(word)) {
      message = "Not in word list"
      shakeRow(statusIndex)
      msgTimer.restart()
      return
    }
    var states = Logic.evaluateGuess(word, solution)
    var nextRows = rows.slice()
    nextRows.push(word)
    var nextEvals = evaluations.slice()
    nextEvals.push(states)
    rows = nextRows
    evaluations = nextEvals
    statusIndex = statusIndex + 1
    currentGuess = ""
    message = ""

    if (Logic.isWin(states)) {
      finished = true
      message = "You got it in " + statusIndex + (statusIndex === 1 ? " guess!" : " guesses!")
      recordGameFinished(true)
    } else if (statusIndex >= 6) {
      finished = true
      lost = true
      message = "The word was " + solution
      recordGameFinished(false)
    }

    saveState()
  }

  function pressKey(label) {
    var l = String(label || "").toLowerCase()
    if (l === "enter") submitGuess()
    else if (l === "backspace") deleteLetter()
    else typeLetter(label)
  }

  // Best mark a key's letter has earned so far, for keyboard coloring.
  function keyFill(letter) {
    var best = Logic.keyboardStates(root.rows, root.evaluations)
    var st = letter ? (best[letter] ? best[letter] : "") : ""
    if (st === "correct") return tileCorrect
    if (st === "present") return tilePresent
    if (st === "absent") return tileAbsent
    return themeKeyAvailable
  }

  function keyTextColor(letter) {
    var best = Logic.keyboardStates(root.rows, root.evaluations)
    var st = letter ? (best[letter] ? best[letter] : "") : ""
    if (st === "correct") return textOnCorrect
    if (st === "present") return textOnPresent
    if (st === "absent") return tileAbsentText
    return foreground
  }

  function fillColorFor(mark) {
    if (mark === "correct") return tileCorrect
    if (mark === "present") return tilePresent
    if (mark === "absent") return tileAbsent
    return "transparent"
  }

  function textColorFor(mark) {
    if (mark === "correct") return textOnCorrect
    if (mark === "present") return textOnPresent
    if (mark === "absent") return tileAbsentText
    return foreground
  }

  function loadSavedState(rawText) {
    root.stateLoaded = true
    try {
      var data = JSON.parse(rawText || "")
      if (!data) return

      var targetDayKey = root.dayKey || Logic.dayKey(new Date())

      // 1. Daily state (supports both new { daily: {...} } format and legacy flat format)
      var dailyData = data.daily || (data.dayKey ? data : null)
      if (dailyData && dailyData.dayKey === targetDayKey && Array.isArray(dailyData.rows)) {
        root.dailyRows = dailyData.rows
        root.dailyEvaluations = dailyData.evaluations || []
        root.dailyStatusIndex = Number(dailyData.statusIndex) || dailyData.rows.length
        root.dailyCurrentGuess = String(dailyData.currentGuess || "")
        root.dailyFinished = Boolean(dailyData.finished)
        root.dailyLost = Boolean(dailyData.lost)
        root.dailyMessage = String(dailyData.message || "")
        if (dailyData.solution) root.dailySolution = dailyData.solution
        if (dailyData.puzzleId) root.dailyPuzzleId = Number(dailyData.puzzleId) || 0
        root.dailyDayKey = targetDayKey
      } else if (dailyData && Array.isArray(dailyData.rows)
                 && Logic.isPrevDailyKey(dailyData.dayKey, targetDayKey)
                 && !dailyData.finished
                 && Array.isArray(dailyData.evaluations) && dailyData.evaluations.length > 0
                 && Date.now() < Logic.parseDateStr(targetDayKey).getTime() + root.rolloverGraceMs
                 && Logic.isStaleDaily(root.dailyDayKey, root.dailySolution, targetDayKey)) {
        // Restart inside the rollover grace window: yesterday's unfinished
        // game is restored as-is and the new puzzle is offered via banner.
        root.dailyRows = dailyData.rows
        root.dailyEvaluations = dailyData.evaluations
        root.dailyStatusIndex = Number(dailyData.statusIndex) || dailyData.rows.length
        root.dailyCurrentGuess = String(dailyData.currentGuess || "")
        root.dailyFinished = false
        root.dailyLost = Boolean(dailyData.lost)
        root.dailyMessage = String(dailyData.message || "")
        if (dailyData.solution) root.dailySolution = dailyData.solution
        if (dailyData.puzzleId) root.dailyPuzzleId = Number(dailyData.puzzleId) || 0
        root.dailyDayKey = String(dailyData.dayKey)
        root.markRolloverPending()
      }

      // 2. Random state
      var randomData = data.random
      if (randomData && randomData.solution) {
        root.randomSolution = randomData.solution
        root.randomPuzzleId = Number(randomData.puzzleId) || 0
        root.randomPrintDate = String(randomData.printDate || "")
        root.randomRows = Array.isArray(randomData.rows) ? randomData.rows : []
        root.randomEvaluations = Array.isArray(randomData.evaluations) ? randomData.evaluations : []
        root.randomStatusIndex = Number(randomData.statusIndex) || root.randomRows.length
        root.randomCurrentGuess = String(randomData.currentGuess || "")
        root.randomFinished = Boolean(randomData.finished)
        root.randomLost = Boolean(randomData.lost)
        root.randomMessage = String(randomData.message || "")
      }

      // 3. Active Mode
      if (data.activeMode === "random" || data.activeMode === "daily" || data.activeMode === "stats") {
        root.gameMode = data.activeMode
      }

      // Apply to active properties
      if (root.gameMode === "random") {
        if (root.randomSolution !== "") {
          root.applyMode("random")
        } else {
          root.fetchRandomGame()
        }
      } else {
        root.applyMode("daily")
      }

      if (root.historyLoaded) {
        root.ensureDailyRecorded()
      }
    } catch (e) {}
  }

  function saveState() {
    root.stashCurrentMode()
    var data = {
      activeMode: root.gameMode,
      daily: {
        dayKey: root.dayKey || Logic.dayKey(new Date()),
        solution: root.dailySolution,
        puzzleId: root.dailyPuzzleId,
        rows: root.dailyRows,
        evaluations: root.dailyEvaluations,
        statusIndex: root.dailyStatusIndex,
        currentGuess: root.dailyCurrentGuess,
        finished: root.dailyFinished,
        lost: root.dailyLost,
        message: root.dailyMessage
      },
      random: (root.randomSolution !== "") ? {
        solution: root.randomSolution,
        puzzleId: root.randomPuzzleId,
        printDate: root.randomPrintDate,
        rows: root.randomRows,
        evaluations: root.randomEvaluations,
        statusIndex: root.randomStatusIndex,
        currentGuess: root.randomCurrentGuess,
        finished: root.randomFinished,
        lost: root.randomLost,
        message: root.randomMessage
      } : null
    }
    stateFile.setText(JSON.stringify(data, null, 2) + "\n")
  }

  // ------------------------------------------------------------ open state

  property bool fullOpen: false

  // Bar/IPC contract (qs.Ui Panel base) drives the window instead of a popup.
  function open() { root.openFullWindow() }
  function close() { root.closeFullWindow() }
  function toggle() {
    if (root.fullOpen) root.closeFullWindow()
    else root.openFullWindow()
  }

  function openFullWindow() {
    root.fullOpen = true
    if (root.gameMode === "daily") {
      root.ensureDailySolution()
    }
  }

  function closeFullWindow() {
    root.fullOpen = false
  }

  function requestClose() {
    root.closeFullWindow()
  }

  function handleTab() {
    // Tab is a no-op in the standalone window.
  }

  // The monitor the user is actually looking at when they click.
  readonly property var fullScreen: {
    var mon = Hyprland.focusedMonitor
    if (mon) {
      var name = String(mon.name || "")
      for (var i = 0; i < Quickshell.screens.length; i++) {
        if (String(Quickshell.screens[i].name) === name) return Quickshell.screens[i]
      }
    }
    return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
  }

  // ----------------------------------------------------------------- button

  implicitWidth: root.vertical ? root.barSize : button.implicitWidth
  implicitHeight: root.vertical ? root.barSize : button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    active: root.fullOpen
    slotSize: Style.bar.iconSlot
    tooltipText: "Daily Wordle"
    iconComponent: Component {
      Item {
        Text {
          anchors.centerIn: parent
          text: "W"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.icon
          font.bold: true
        }
      }
    }
    onPressed: function(b) {
      if (b === Qt.RightButton) {
        if (root.bar) root.bar.run("xdg-open https://www.nytimes.com/games/wordle/index.html")
      } else {
        root.toggle()
      }
    }
  }

  // ------------------------------------------- full window (single click)

  PanelWindow {
    id: fullWindow
    visible: root.fullOpen
    screen: root.bar && root.bar.window ? root.bar.window.screen : root.fullScreen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "akshad-wordle-full"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.fullOpen
      ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    onVisibleChanged: if (visible) Qt.callLater(function() {
      if (root.fullOpen) fullGame.keyCatcher.forceActiveFocus()
    })

    // Dimmed background overlay (scrim)
    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
    }

    // Click anywhere off the card closes the window.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onClicked: root.closeFullWindow()
    }

    Rectangle {
      id: fullCard
      anchors.centerIn: parent
      width: fullGame.implicitWidth + Style.spacing.popupPadding * 2
      height: fullGame.implicitHeight + Style.spacing.popupPadding * 2
      radius: Style.cornerRadius
      color: Commons.Color.popups.background
      border.width: 1
      border.color: Commons.Color.popups.border

      // Swallow clicks on the card so they don't reach the dismiss area.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
      }

      Game {
        id: fullGame
        host: root
        contentWidth: Style.space(380)
        anchors.centerIn: parent
      }
    }
  }

  // Dismiss the full window from other monitors too.
  Variants {
    model: root.fullOpen ? Quickshell.screens : []

    delegate: Component {
      PanelWindow {
        required property var modelData

        screen: modelData
        visible: root.fullOpen && !!fullWindow.screen && modelData.name !== fullWindow.screen.name
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "akshad-wordle-full-dismiss"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
          top: true
          bottom: true
          left: true
          right: true
        }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.AllButtons
          onPressed: root.closeFullWindow()
        }
      }
    }
  }

  // ---- IPC: `omarchy-shell shell summon akshad135.wordle` ------------------

  IpcHandler {
    target: root.ipcTarget

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function refresh() { root.ensureDailySolution() }
  }

  // ------------------------------------------------------------- data fetch

  Process {
    id: clipProc
    running: false
    command: ["wl-copy", ""]
  }

  property string dailyFetchedText: ""
  property string dailyRequestedKey: ""   // day key the in-flight fetch targets
  Process {
    id: dailyFetchProc
    running: false
    command: ["curl", "-fsS", "--proto", "=https", "--max-time", "12", ""]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.dailyFetchedText = String(text).trim()
    }
    onExited: function(exitCode) { root.onDailyFetchDone(exitCode === 0) }
  }

  property string randomFetchedText: ""
  Process {
    id: randomFetchProc
    running: false
    command: ["curl", "-fsS", "--proto", "=https", "--max-time", "12", ""]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.randomFetchedText = String(text).trim()
    }
    onExited: function(exitCode) { root.onRandomFetchDone(exitCode === 0) }
  }

  Component.onCompleted: {
    Data.init(AnswerMod.ANSWERS, GuessMod.GUESSES)
    root.ensureDailySolution()
  }
}
