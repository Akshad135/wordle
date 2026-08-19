// Daily NYT Wordle in the Omarchy bar.
//
// A theme-colored "W" in the bar. One interaction: click it and the whole
// game opens as a floating window at the literal center of the screen
// (btop-style). The official NYT answer is fetched once per day from
// https://www.nytimes.com/svc/wordle/v2/<YYYY-MM-DD>.json with a bundled
// deterministic fallback when the network is down.
//
// Root is qs.Ui Panel (same shape as the Tailscale widget); the board lives
// in Game.qml.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons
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

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property real tileSize: Style.space(44)
  readonly property real tileGap: Style.space(4)
  readonly property real keyHeight: Style.space(40)
  readonly property real keyGap: Style.space(4)

  // ------------------------------------------------------------- game state

  property string gameMode: "daily"      // "daily" | "random"
  property string solution: ""
  property int puzzleId: 0
  property string printDate: ""
  property string source: ""             // "nyt" | "offline"
  property string dayKey: ""
  property var rows: []                  // submitted guesses, uppercase
  property var evaluations: []           // parallel arrays of tile states
  property int statusIndex: 0            // next row to fill [0..6]
  property string currentGuess: ""
  property bool finished: false
  property bool lost: false
  property string message: ""            // errors, result announcements
  property string fetchedText: ""

  // Memory stash for Random mode across tab toggles
  property string randomSolution: ""
  property int randomPuzzleId: 0
  property string randomPrintDate: ""
  property string randomSource: ""
  property var randomRows: []
  property var randomEvaluations: []
  property int randomStatusIndex: 0
  property string randomCurrentGuess: ""
  property bool randomFinished: false
  property bool randomLost: false
  property string randomMessage: ""

  readonly property bool loading: solution === ""
  readonly property string idLine: {
    if (source === "offline") return "OFFLINE"
    if (gameMode === "daily") return puzzleId > 0 ? "#" + puzzleId : ""
    return puzzleId > 0 ? ("#" + puzzleId + (printDate ? " • " + printDate : "")) : "RANDOM"
  }
  readonly property string statusText: loading
    ? (gameMode === "random" ? "Loading random word…" : "Loading today's word…")
    : message

  // --------------------------------------------------------------- lifecycle

  FileView {
    id: stateFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/wordle-state.json"
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: if (root.gameMode === "daily") root.loadSavedState(text())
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

  function loadHistory(rawText) {
    try {
      var data = JSON.parse(rawText || "")
      if (data && (data.daily || data.random || data.summary)) {
        if (!data.summary || !data.summary.distributionTotal) {
          data.summary = Logic.computeSummary(data, Logic.dayKey(new Date()))
        }
        root.history = data
      }
    } catch (e) {}
  }

  function saveHistory() {
    if (!root.history) return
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
      guesses: root.rows,
      evaluations: root.evaluations,
      guessesCount: root.statusIndex,
      win: isWin,
      timestamp: Date.now()
    }
    root.history = Logic.recordGame(root.history, entry)
    root.saveHistory()
  }

  function setMode(mode) {
    if (mode === root.gameMode) return
    if (mode === "daily") {
      // Stash current random game if coming from random
      if (root.gameMode === "random") {
        root.randomSolution = root.solution
        root.randomPuzzleId = root.puzzleId
        root.randomPrintDate = root.printDate
        root.randomSource = root.source
        root.randomRows = root.rows
        root.randomEvaluations = root.evaluations
        root.randomStatusIndex = root.statusIndex
        root.randomCurrentGuess = root.currentGuess
        root.randomFinished = root.finished
        root.randomLost = root.lost
        root.randomMessage = root.message
      }

      root.gameMode = "daily"
      root.ensureSolution()
      root.loadSavedState(stateFile.text())
    } else if (mode === "random") {
      if (root.gameMode === "daily") {
        // Persist daily game
        root.saveState()
      }

      root.gameMode = "random"
      if (root.randomSolution !== "") {
        root.solution = root.randomSolution
        root.puzzleId = root.randomPuzzleId
        root.printDate = root.randomPrintDate
        root.source = root.randomSource
        root.rows = root.randomRows
        root.evaluations = root.randomEvaluations
        root.statusIndex = root.randomStatusIndex
        root.currentGuess = root.randomCurrentGuess
        root.finished = root.randomFinished
        root.lost = root.randomLost
        root.message = root.randomMessage
      } else {
        root.fetchRandomGame()
      }
    } else if (mode === "stats") {
      if (root.gameMode === "daily") {
        root.saveState()
      } else if (root.gameMode === "random") {
        root.randomSolution = root.solution
        root.randomPuzzleId = root.puzzleId
        root.randomPrintDate = root.printDate
        root.randomSource = root.source
        root.randomRows = root.rows
        root.randomEvaluations = root.evaluations
        root.randomStatusIndex = root.statusIndex
        root.randomCurrentGuess = root.currentGuess
        root.randomFinished = root.finished
        root.randomLost = root.lost
        root.randomMessage = root.message
      }
      root.gameMode = "stats"
    }
  }

  function fetchRandomGame() {
    var d = Logic.randomPastDate()
    var key = Logic.dayKey(d)
    root.solution = ""
    root.puzzleId = 0
    root.printDate = ""
    root.source = ""
    root.rows = []
    root.evaluations = []
    root.statusIndex = 0
    root.currentGuess = ""
    root.finished = false
    root.lost = false
    root.message = ""

    if (fetchProc.running) fetchProc.running = false
    fetchProc.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "12", Data.apiUrl(key)]
    fetchProc.running = true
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

  function startNewGame() {
    dayKey = Logic.dayKey(new Date())
    solution = Data.solution()
    puzzleId = Data.id()
    printDate = ""
    source = Data.source()
    rows = []
    evaluations = []
    statusIndex = 0
    currentGuess = ""
    finished = false
    lost = false
    message = ""
    if (gameMode === "daily") loadSavedState(stateFile.text())
  }

  function ensureSolution() {
    var key = Logic.dayKey(new Date())
    if (Data.isSettled() && Data.dayKey() === key) {
      if (root.dayKey !== key || root.solution === "") root.startNewGame()
      return
    }
    if (fetchProc.running) return
    if (root.dayKey !== key) root.startNewGame()
    fetchProc.command = ["curl", "-fsS", "--proto", "=https", "--max-time", "12", Data.apiUrl(key)]
    fetchProc.running = true
  }

  function onFetchDone(ok) {
    if (ok) {
      var parsed = Data.parseFetch(root.fetchedText)
      if (parsed) {
        if (root.gameMode === "daily") {
          Data.settle(parsed.solution, parsed.id, "nyt")
          root.startNewGame()
        } else {
          root.solution = parsed.solution
          root.puzzleId = parsed.id
          root.printDate = parsed.printDate
          root.source = "nyt"
          root.rows = []
          root.evaluations = []
          root.statusIndex = 0
          root.currentGuess = ""
          root.finished = false
          root.lost = false
          root.message = ""
        }
        return
      }
    }
    // API unreachable or unparseable fallback
    if (root.gameMode === "daily") {
      Data.settle(Data.fallback(), 0, "offline")
      root.startNewGame()
      root.message = "Offline — showing a bundled word"
    } else {
      var fb = Data.randomFallback()
      root.solution = fb.solution
      root.puzzleId = fb.id
      root.printDate = fb.printDate
      root.source = "offline"
      root.rows = []
      root.evaluations = []
      root.statusIndex = 0
      root.currentGuess = ""
      root.finished = false
      root.lost = false
      root.message = "Offline — showing a bundled word"
    }
  }

  onFullOpenChanged: if (fullOpen && gameMode === "daily") root.ensureSolution()

  // Midnight rollover while the window is loaded starts the next day's game
  // without a shell restart.
  SystemClock {
    precision: SystemClock.Minutes
    onDateChanged: root.ensureSolution()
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
    try {
      var data = JSON.parse(rawText || "")
      if (data && data.dayKey === root.dayKey && Array.isArray(data.rows)) {
        root.rows = data.rows
        root.evaluations = data.evaluations || []
        root.statusIndex = Number(data.statusIndex) || data.rows.length
        root.finished = Boolean(data.finished)
        root.lost = Boolean(data.lost)
        if (data.message) root.message = data.message

        if (root.finished && root.history && (!root.history.daily || !root.history.daily[root.dayKey])) {
          var isWin = !root.lost && root.evaluations.length > 0 && Logic.isWin(root.evaluations[root.evaluations.length - 1])
          root.recordGameFinished(isWin)
        }
      }
    } catch (e) {}
  }

  function saveState() {
    if (root.gameMode !== "daily" || !root.dayKey) return
    var data = {
      dayKey: root.dayKey,
      rows: root.rows,
      evaluations: root.evaluations,
      statusIndex: root.statusIndex,
      finished: root.finished,
      lost: root.lost,
      message: root.message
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
    root.ensureSolution()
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

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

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
      color: Color.menu.scrim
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
      color: Color.popups.background
      border.width: 1
      border.color: Color.popups.border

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

  // ---- IPC: `omarchy-shell shell summon akshad.wordle` ---------------------

  IpcHandler {
    target: root.ipcTarget

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function refresh() { root.ensureSolution() }
  }

  // ------------------------------------------------------------- data fetch

  Process {
    id: clipProc
    running: false
    command: ["wl-copy", ""]
  }

  Process {
    id: fetchProc
    running: false
    command: ["curl", "-fsS", "--max-time", "12", ""]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.fetchedText = String(text).trim()
    }
    onExited: function(exitCode) { root.onFetchDone(exitCode === 0) }
  }

  Component.onCompleted: {
    Data.init(AnswerMod.ANSWERS, GuessMod.GUESSES)
    root.ensureSolution()
  }
}
