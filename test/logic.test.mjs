// Logic.js unit tests. Run with: node test/logic.test.mjs
import fs from "node:fs"
import path from "node:path"
import { fileURLToPath } from "node:url"

const dir = path.dirname(fileURLToPath(import.meta.url))
const src = fs.readFileSync(path.join(dir, "..", "Logic.js"), "utf8")

// QML JS modules export via bare functions/vars; expose them through a sandbox.
const sandbox = {}
const Logic = new Function(src + `
  return {
    daysSinceLaunch, dayKey, isGuessLength, evaluateGuess, isWin,
    keyboardStates, isStaleDaily, computeStreaks, computeSummary,
    recordGame, generateHeatmap, formatShareText
  }
`).call(sandbox)

let passed = 0
let failed = 0

function check(name, actual, expected) {
  const a = JSON.stringify(actual)
  const e = JSON.stringify(expected)
  if (a === e) { passed++; console.log("  ok  " + name) }
  else { failed++; console.log("FAIL  " + name + "\n      expected " + e + "\n      actual   " + a) }
}

console.log("== evaluateGuess ==")

// Identical guess.
check("cigar vs cigar -> all correct",
  Logic.evaluateGuess("cigar", "cigar"),
  ["correct","correct","correct","correct","correct"])

// Completely disjoint letters.
check("abcde vs xyzzy -> all absent",
  Logic.evaluateGuess("abcde", "xyzzy"),
  ["absent","absent","absent","absent","absent"])

// Single present letter.
check("tares vs cigar -> T absent, A/R present, E/S absent",
  Logic.evaluateGuess("tares", "cigar"),
  ["absent","present","present","absent","absent"])

// Double letter in guess, single in solution: second L is absent, but the
// remaining solution O is still available for a later present.
check("allow vs alone -> one L, then O present",
  Logic.evaluateGuess("allow", "alone"),
  ["correct","correct","absent","present","absent"])

// Double letter in solution: both guess T's find a home (o,t,t,e,r in roost).
check("otter vs roost -> T x2 present, R present, E absent",
  Logic.evaluateGuess("otter", "roost"),
  ["present","present","absent","absent","present"])

// Guess has more of a letter than the solution: only first L/A are present.
check("llama vs aglow -> one L, one A",
  Logic.evaluateGuess("llama", "aglow"),
  ["present","absent","present","absent","absent"])

console.log("== isWin ==")
check("isWin all correct", Logic.isWin(["correct","correct","correct","correct","correct"]), true)
check("isWin one absent", Logic.isWin(["correct","correct","absent","correct","correct"]), false)

console.log("== day math ==")
check("2021-06-19 is day 0", Logic.daysSinceLaunch(new Date(2021, 5, 19)), 0)
check("2021-06-20 is day 1", Logic.daysSinceLaunch(new Date(2021, 5, 20)), 1)
check("dayKey formats", Logic.dayKey(new Date(2021, 0, 5)), "2021-01-05")

console.log("== keyboardStates ==")
check("merge absent<present<correct",
  Logic.keyboardStates(["allow"], [["correct","correct","absent","absent","absent"]]),
  { A: "correct", L: "correct", O: "absent", W: "absent" })
check("correct wins over present for same letter, all letters tracked",
  Logic.keyboardStates(
    ["tares", "cigar"],
    [["absent","present","present","absent","absent"],
     ["correct","correct","correct","correct","correct"]]),
  { T: "absent", A: "correct", R: "correct", E: "absent", S: "absent",
    C: "correct", I: "correct", G: "correct" })

console.log("== isStaleDaily ==")
// Same day, same word: keep in-progress rows.
check("same key + solution is not stale",
  Logic.isStaleDaily("2026-08-21", "STRIP", "2026-08-21"), false)
// New day: yesterday's progress must be cleared.
check("different key is stale",
  Logic.isStaleDaily("2026-08-20", "STRIP", "2026-08-21"), true)
// Nothing applied yet (fresh start or after a failed fetch).
check("empty stored solution is stale",
  Logic.isStaleDaily("", "", "2026-08-21"), true)
check("null-ish inputs are stale",
  Logic.isStaleDaily(null, null, "2026-08-21"), true)

console.log("== computeStreaks ==")
const dailyData = {
  "2026-08-10": { win: true },
  "2026-08-11": { win: true },
  "2026-08-12": { win: true },
  "2026-08-14": { win: true },
  "2026-08-15": { win: true },
  "2026-08-16": { win: true },
  "2026-08-17": { win: true },
  "2026-08-18": { win: true },
  "2026-08-19": { win: true }
}
const sToday = Logic.computeStreaks(dailyData, "2026-08-19")
check("current streak is 6 (14th-19th)", sToday.currentStreak, 6)
check("max streak is 6", sToday.maxStreak, 6)

const sTomorrowNotPlayed = Logic.computeStreaks(dailyData, "2026-08-20")
check("current streak stays alive if yesterday was won", sTomorrowNotPlayed.currentStreak, 6)

const sMissedTwoDays = Logic.computeStreaks(dailyData, "2026-08-22")
check("current streak drops to 0 if missed", sMissedTwoDays.currentStreak, 0)

console.log("== recordGame & computeSummary ==")
let history = {}
const h1 = history
history = Logic.recordGame(history, {
  date: "2026-08-18",
  mode: "daily",
  id: 1765,
  solution: "STRIP",
  guesses: ["CRANE", "STRIP"],
  evaluations: [["absent","absent","absent","absent","absent"], ["correct","correct","correct","correct","correct"]],
  guessesCount: 2,
  win: true
})
check("recordGame returns a new object reference", history !== h1, true)

history = Logic.recordGame(history, {
  date: "2026-08-19",
  mode: "daily",
  id: 1766,
  solution: "GRILL",
  guesses: ["PUDGE", "GRIPE", "BLOWS", "GRILL"],
  evaluations: [
    ["absent","absent","absent","present","absent"],
    ["correct","correct","correct","absent","absent"],
    ["absent","present","absent","absent","absent"],
    ["correct","correct","correct","correct","correct"]
  ],
  guessesCount: 4,
  win: true
})
history = Logic.recordGame(history, {
  date: "2026-08-19",
  mode: "random",
  solution: "AUDIO",
  guesses: ["AUDIO"],
  evaluations: [["correct","correct","correct","correct","correct"]],
  guessesCount: 1,
  win: true
})

check("playedDaily count", history.summary.playedDaily, 2)
check("wonDaily count", history.summary.wonDaily, 2)
check("playedRandom count", history.summary.playedRandom, 1)
check("wonRandom count", history.summary.wonRandom, 1)
check("playedTotal count", history.summary.playedTotal, 3)
check("distributionDaily 2 guesses", history.summary.distributionDaily["2"], 1)
check("distributionDaily 4 guesses", history.summary.distributionDaily["4"], 1)
check("distributionTotal 1 guess (random)", history.summary.distributionTotal["1"], 1)
check("distributionTotal 2 guesses (daily)", history.summary.distributionTotal["2"], 1)
check("distributionTotal 4 guesses (daily)", history.summary.distributionTotal["4"], 1)
check("avgGuessesTotal", history.summary.avgGuessesTotal, "2.3")
check("currentDailyStreak", history.summary.currentDailyStreak, 2)

console.log("== recordGame loss ==")
let lossHistory = Logic.recordGame(history, {
  date: "2026-08-20",
  mode: "daily",
  id: 1767,
  solution: "FOLLY",
  guesses: ["CRANE", "TOILS", "DOLLY", "POLLY", "MOLLY", "JOLLY"],
  evaluations: [
    ["absent","absent","absent","absent","absent"],
    ["absent","correct","absent","correct","absent"],
    ["absent","correct","correct","correct","correct"],
    ["absent","correct","correct","correct","correct"],
    ["absent","correct","correct","correct","correct"],
    ["absent","correct","correct","correct","correct"]
  ],
  guessesCount: 6,
  win: false
})
check("loss increments playedDaily", lossHistory.summary.playedDaily, 3)
check("loss does not increment wonDaily", lossHistory.summary.wonDaily, 2)
check("loss records in fail distribution", lossHistory.summary.distributionDaily["fail"], 1)
check("loss resets current daily streak", lossHistory.summary.currentDailyStreak, 0)
check("loss preserves max daily streak", lossHistory.summary.maxDailyStreak, 2)

console.log("== generateHeatmap ==")
const grid = Logic.generateHeatmap(lossHistory, 4, new Date(2026, 7, 20))
check("grid has 28 days for 4 weeks", grid.length, 28)
const todayCell = grid.find(c => c.date === "2026-08-20")
check("today cell is found", !!todayCell, true)
check("today cell has daily game", todayCell.hasDaily, true)
check("today cell status is fail for loss", todayCell.status, "fail")

console.log("== formatShareText ==")
const share = Logic.formatShareText(history.daily["2026-08-19"])
check("share text contains header", share.includes("Wordle #1766 4/6"), true)
check("share text contains 4 rows of emojis", share.split("\n").filter(l => l.includes("🟩") || l.includes("⬛") || l.includes("🟨")).length, 4)

const lossShare = Logic.formatShareText(lossHistory.daily["2026-08-20"])
check("loss share text shows X/6", lossShare.includes("Wordle #1767 X/6"), true)

console.log("\n" + passed + " passed, " + failed + " failed")
process.exit(failed === 0 ? 0 : 1)

