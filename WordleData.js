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

var shared = { dayKey: "", solution: "", id: 0, source: "" }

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

function randomFallback() {
  if (answersList.length === 0) return { solution: "", id: 0, printDate: "" }
  var idx = Math.floor(Math.random() * answersList.length)
  var d = new Date(new Date(2021, 5, 19).getTime() + idx * 86400000)
  return {
    solution: String(answersList[idx] || "").toUpperCase(),
    id: idx + 1,
    printDate: dayKeyOf(d)
  }
}

function settle(solution, id, source) {
  shared = {
    dayKey: dayKeyOf(new Date()),
    solution: String(solution || "").toUpperCase(),
    id: Number(id) || 0,
    source: String(source || "")
  }
}

// Local-midnight days since 2021-06-19 (Wordle #1); duplicates Logic.js's
// helper so this leaf file stays free of JS-to-JS imports.
function dayIndex(date) {
  var d = new Date(date.getFullYear(), date.getMonth(), date.getDate())
  var launch = new Date(2021, 5, 19)
  return Math.round((d - launch) / 86400000)
}

function dayKeyOf(date) {
  function p(n) { return n < 10 ? "0" + n : String(n) }
  return date.getFullYear() + "-" + p(date.getMonth() + 1) + "-" + p(date.getDate())
}

// Offline/API-failure fallback: a deterministic bundled word for the day.
function fallback() {
  if (answersList.length === 0) return ""
  var idx = ((dayIndex(new Date()) % answersList.length) + answersList.length) % answersList.length
  return String(answersList[idx] || "").toUpperCase()
}

function dayKey() { return shared.dayKey }
function solution() { return shared.solution }
function id() { return shared.id }
function source() { return shared.source }
function isSettled() { return shared.solution !== "" }