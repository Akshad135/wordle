// Shared Wordle data layer: fetching, per-day caching, and the valid-word
// set. QML JS modules are shared per engine, so this state lives once per
// shell process even with one bar widget per monitor.
//
// Word lists are injected at startup (Data.init) because QML's JS dialect
// cannot import other JavaScript files — the QML entry point imports the
// data modules instead.

// ---- valid-guess set (answers + accepted guesses, merged lazily) --------

var answersList = []
var guessesList = []
var wordSet = null

function init(answers, guesses) {
  answersList = Array.isArray(answers) ? answers : []
  guessesList = Array.isArray(guesses) ? guesses : []
  wordSet = null
}

function validWords() {
  if (wordSet) return wordSet
  wordSet = {}
  var i
  for (i = 0; i < answersList.length; i++) wordSet[String(answersList[i]).toUpperCase()] = true
  for (i = 0; i < guessesList.length; i++) wordSet[String(guessesList[i]).toUpperCase()] = true
  return wordSet
}

function isWord(word) {
  return validWords()[String(word || "").toUpperCase()] === true
}

// ---- per-day puzzle state ------------------------------------------------

var shared = { dayKey: "", solution: "", id: 0 }

function apiUrl(key) {
  return "https://www.nytimes.com/svc/wordle/v2/" + key + ".json"
}

// NYT v2 daily endpoint: {"id":1766,"solution":"strip","print_date":"2026-08-18",...}
function parseFetch(text) {
  var data = null
  try {
    data = JSON.parse(String(text || ""))
  } catch (e) {
    return null
  }
  if (!data || !data.solution) return null
  return {
    solution: String(data.solution).toUpperCase(),
    id: Number(data.id) || 0,
    printDate: String(data.print_date || "")
  }
}

// Stamp the shared cache with an explicit dayKey (the puzzle's own
// print_date) rather than wall-clock time, so a fetch response that lands
// just after midnight still records itself as the previous day's puzzle.
function settle(solution, id, dayKey) {
  shared = {
    dayKey: String(dayKey || "") || dayKeyOf(new Date()),
    solution: String(solution || "").toUpperCase(),
    id: Number(id) || 0
  }
}

function dayKeyOf(date) {
  function p(n) { return n < 10 ? "0" + n : String(n) }
  return date.getFullYear() + "-" + p(date.getMonth() + 1) + "-" + p(date.getDate())
}

function dayKey() { return shared.dayKey }
function solution() { return shared.solution }
function id() { return shared.id }
function isSettled() { return shared.solution !== "" }