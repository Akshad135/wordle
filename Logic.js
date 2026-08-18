// Pure Wordle game logic. No Qt/QML dependencies on purpose: the tests in
// test/logic.test.mjs run this file in a plain JS engine.

// Wordle #1 was published 2021-06-19. Day indexing is based on local
// midnight so a puzzle stays "today's" until the local date rolls over,
// matching how the NYT site treats its own day boundary.
var LAUNCH_LOCAL = new Date(2021, 5, 19)

function daysSinceLaunch(date) {
  var d = new Date(date.getFullYear(), date.getMonth(), date.getDate())
  return Math.round((d - LAUNCH_LOCAL) / 86400000)
}

// Local date as YYYY-MM-DD, the format the NYT v2 API expects.
function dayKey(date) {
  function p(n) { return n < 10 ? "0" + n : String(n) }
  return date.getFullYear() + "-" + p(date.getMonth() + 1) + "-" + p(date.getDate())
}

function isGuessLength(word) {
  return /^[A-Za-z]{5}$/.test(String(word || ""))
}

// Wordle's letter-marking rules: each solution letter can satisfy at most
// one guess letter. Greens claim their letters first, then yellows take
// whatever remains — this is what keeps double-letter guesses honest
// ("ALLOW" against a solution with one L marks the second L absent).
function evaluateGuess(guess, solution) {
  var g = String(guess || "").toUpperCase()
  var s = String(solution || "").toUpperCase()
  var n = s.length
  var states = new Array(n).fill("absent")
  var used = new Array(n).fill(false)

  for (var i = 0; i < n; i++) {
    if (g[i] === s[i]) { states[i] = "correct"; used[i] = true }
  }
  for (var i = 0; i < n; i++) {
    if (states[i] === "correct") continue
    for (var j = 0; j < n; j++) {
      if (!used[j] && g[i] === s[j]) { states[i] = "present"; used[j] = true; break }
    }
  }
  return states
}

function isWin(states) {
  for (var i = 0; i < states.length; i++) if (states[i] !== "correct") return false
  return true
}

var STATE_RANK = { absent: 0, present: 1, correct: 2 }

// Roll every submitted guess's marks into a per-letter best-state map for
// keyboard coloring (absent < present < correct).
function keyboardStates(guesses, evaluations) {
  var best = {}
  for (var r = 0; r < guesses.length && r < evaluations.length; r++) {
    var word = String(guesses[r] || "").toUpperCase()
    var row = evaluations[r] || []
    for (var i = 0; i < row.length; i++) {
      var letter = word[i]
      var cur = row[i]
      if (!letter || !cur || STATE_RANK[cur] === undefined) continue
      var prev = best[letter]
      if (!prev || STATE_RANK[cur] > STATE_RANK[prev]) best[letter] = cur
    }
  }
  return best
}

// Offline fallback: a deterministic pick from the bundled answer list that
// advances one word per day. The bundled list is a snapshot with its own
// numbering, so this does not claim to match NYT's official puzzle number —
// it only guarantees a stable, sensible word when the network is down.
function fallbackSolution(answers, di) {
  if (!answers || answers.length === 0) return ""
  var idx = ((di % answers.length) + answers.length) % answers.length
  return String(answers[idx] || "").toUpperCase()
}

function randomPastDate() {
  var now = new Date()
  var todayDays = daysSinceLaunch(now)
  var maxDays = Math.max(1, todayDays - 1)
  var randomDay = Math.floor(Math.random() * maxDays)
  return new Date(LAUNCH_LOCAL.getTime() + randomDay * 86400000)
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    daysSinceLaunch: daysSinceLaunch,
    dayKey: dayKey,
    isGuessLength: isGuessLength,
    evaluateGuess: evaluateGuess,
    isWin: isWin,
    keyboardStates: keyboardStates,
    fallbackSolution: fallbackSolution,
    randomPastDate: randomPastDate,
    LAUNCH_LOCAL: LAUNCH_LOCAL
  }
}