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
    keyboardStates, fallbackSolution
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

console.log("== fallbackSolution ==")
const answers = ["cigar", "rebut", "sissy"]
check("modulo wrap", Logic.fallbackSolution(answers, 0), "CIGAR")
check("negative day", Logic.fallbackSolution(answers, -1), "SISSY")
check("empty list", Logic.fallbackSolution([], 5), "")

console.log("\n" + passed + " passed, " + failed + " failed")
process.exit(failed === 0 ? 0 : 1)
