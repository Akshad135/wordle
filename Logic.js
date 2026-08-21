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

// True when stashed daily progress belongs to another day (or nothing has
// been applied yet) and must be cleared before applying `key`'s solution.
// This is the guard that keeps yesterday's rows, evaluations, or finished
// flag from leaking into today's puzzle.
function isStaleDaily(storedDayKey, storedSolution, key) {
  if (String(storedSolution || "") === "") return true
  return String(storedDayKey || "") !== String(key || "")
}

// True when `prevKey` is exactly one calendar day before `key`.
function isPrevDailyKey(prevKey, key) {
  var a = parseDateStr(prevKey)
  var b = parseDateStr(key)
  if (isNaN(a.getTime()) || isNaN(b.getTime())) return false
  return Math.round((b - a) / 86400000) === 1
}

function randomPastDate() {
  var now = new Date()
  var todayDays = daysSinceLaunch(now)
  var maxDays = Math.max(1, todayDays - 1)
  var randomDay = Math.floor(Math.random() * maxDays)
  return new Date(LAUNCH_LOCAL.getTime() + randomDay * 86400000)
}

function parseDateStr(str) {
  if (!str) return new Date()
  var parts = String(str).split("-")
  if (parts.length !== 3) return new Date()
  return new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]))
}

function computeStreaks(dailyMap, todayStr) {
  dailyMap = dailyMap || {}
  var keys = Object.keys(dailyMap).sort()
  var maxStreak = 0
  var runningStreak = 0
  var prevDate = null

  for (var i = 0; i < keys.length; i++) {
    var k = keys[i]
    var entry = dailyMap[k]
    var d = parseDateStr(k)

    if (entry && entry.win) {
      if (prevDate) {
        var diff = Math.round((d - prevDate) / 86400000)
        if (diff === 1) {
          runningStreak++
        } else if (diff > 1) {
          runningStreak = 1
        }
      } else {
        runningStreak = 1
      }
      prevDate = d
      if (runningStreak > maxStreak) maxStreak = runningStreak
    } else {
      runningStreak = 0
      prevDate = null
    }
  }

  // Current streak check
  var currentStreak = 0
  var refDate = todayStr ? parseDateStr(todayStr) : new Date()
  var refKey = dayKey(refDate)
  var yesterday = new Date(refDate.getFullYear(), refDate.getMonth(), refDate.getDate() - 1)
  var yesterdayKey = dayKey(yesterday)

  var startKey = ""
  if (dailyMap[refKey]) {
    if (dailyMap[refKey].win) {
      startKey = refKey
    }
  } else if (dailyMap[yesterdayKey] && dailyMap[yesterdayKey].win) {
    startKey = yesterdayKey
  }

  if (startKey) {
    var checkDate = parseDateStr(startKey)
    while (true) {
      var ck = dayKey(checkDate)
      if (dailyMap[ck] && dailyMap[ck].win) {
        currentStreak++
        checkDate = new Date(checkDate.getFullYear(), checkDate.getMonth(), checkDate.getDate() - 1)
      } else {
        break
      }
    }
  }

  return {
    currentStreak: currentStreak,
    maxStreak: maxStreak
  }
}

function computeSummary(history, todayStr) {
  history = history || {}
  var daily = history.daily || {}
  var random = history.random || []

  var dailyKeys = Object.keys(daily)
  var playedDaily = 0
  var wonDaily = 0
  var totalGuessesDaily = 0
  var distDaily = { "1": 0, "2": 0, "3": 0, "4": 0, "5": 0, "6": 0, "fail": 0 }

  for (var i = 0; i < dailyKeys.length; i++) {
    var g = daily[dailyKeys[i]]
    if (!g) continue
    playedDaily++
    if (g.win) {
      wonDaily++
      var gc = Math.min(6, Math.max(1, Number(g.guessesCount) || 1))
      distDaily[String(gc)] = (distDaily[String(gc)] || 0) + 1
      totalGuessesDaily += gc
    } else {
      distDaily["fail"] = (distDaily["fail"] || 0) + 1
    }
  }

  var playedRandom = 0
  var wonRandom = 0
  var totalGuessesRandom = 0
  var distRandom = { "1": 0, "2": 0, "3": 0, "4": 0, "5": 0, "6": 0, "fail": 0 }

  for (var j = 0; j < random.length; j++) {
    var rg = random[j]
    if (!rg) continue
    playedRandom++
    if (rg.win) {
      wonRandom++
      var rgc = Math.min(6, Math.max(1, Number(rg.guessesCount) || 1))
      distRandom[String(rgc)] = (distRandom[String(rgc)] || 0) + 1
      totalGuessesRandom += rgc
    } else {
      distRandom["fail"] = (distRandom["fail"] || 0) + 1
    }
  }

  var distTotal = { "1": 0, "2": 0, "3": 0, "4": 0, "5": 0, "6": 0, "fail": 0 }
  for (var k = 1; k <= 6; k++) {
    distTotal[String(k)] = (distDaily[String(k)] || 0) + (distRandom[String(k)] || 0)
  }
  distTotal["fail"] = (distDaily["fail"] || 0) + (distRandom["fail"] || 0)

  var streaks = computeStreaks(daily, todayStr || dayKey(new Date()))
  var totalPlayed = playedDaily + playedRandom
  var totalWon = wonDaily + wonRandom
  var totalGuesses = totalGuessesDaily + totalGuessesRandom

  return {
    playedDaily: playedDaily,
    wonDaily: wonDaily,
    winRateDaily: playedDaily > 0 ? Math.round((wonDaily / playedDaily) * 100) : 0,
    avgGuessesDaily: wonDaily > 0 ? (totalGuessesDaily / wonDaily).toFixed(1) : "0.0",
    distributionDaily: distDaily,
    currentDailyStreak: streaks.currentStreak,
    maxDailyStreak: streaks.maxStreak,

    playedRandom: playedRandom,
    wonRandom: wonRandom,
    winRateRandom: playedRandom > 0 ? Math.round((wonRandom / playedRandom) * 100) : 0,
    avgGuessesRandom: wonRandom > 0 ? (totalGuessesRandom / wonRandom).toFixed(1) : "0.0",
    distributionRandom: distRandom,

    playedTotal: totalPlayed,
    wonTotal: totalWon,
    winRateTotal: totalPlayed > 0 ? Math.round((totalWon / totalPlayed) * 100) : 0,
    avgGuessesTotal: totalWon > 0 ? (totalGuesses / totalWon).toFixed(1) : "0.0",
    distributionTotal: distTotal
  }
}

function recordGame(history, gameData) {
  var base = history || {}
  var daily = {}
  if (base.daily) {
    var dailyKeys = Object.keys(base.daily)
    for (var k = 0; k < dailyKeys.length; k++) {
      daily[dailyKeys[k]] = base.daily[dailyKeys[k]]
    }
  }
  var random = Array.isArray(base.random) ? base.random.slice() : []

  var dateKey = gameData.date || dayKey(new Date())
  var entry = {
    date: dateKey,
    mode: gameData.mode || "daily",
    id: Number(gameData.id) || 0,
    solution: String(gameData.solution || "").toUpperCase(),
    printDate: String(gameData.printDate || ""),
    guesses: Array.isArray(gameData.guesses) ? gameData.guesses.slice() : [],
    evaluations: Array.isArray(gameData.evaluations) ? gameData.evaluations.slice() : [],
    guessesCount: Number(gameData.guessesCount) || (gameData.guesses ? gameData.guesses.length : 0),
    win: Boolean(gameData.win),
    timestamp: Number(gameData.timestamp) || Date.now()
  }

  if (entry.mode === "daily") {
    daily[dateKey] = entry
  } else {
    random.push(entry)
  }

  var newHistory = {
    daily: daily,
    random: random
  }
  newHistory.summary = computeSummary(newHistory, dateKey)
  return newHistory
}

function generateHeatmap(history, numWeeks, refDate) {
  history = history || {}
  var daily = history.daily || {}
  var random = history.random || []

  // Group random games by date
  var randomByDate = {}
  for (var i = 0; i < random.length; i++) {
    var rg = random[i]
    if (rg && rg.date) {
      if (!randomByDate[rg.date]) randomByDate[rg.date] = []
      randomByDate[rg.date].push(rg)
    }
  }

  var end = refDate ? new Date(refDate.getFullYear(), refDate.getMonth(), refDate.getDate()) : new Date()
  end.setHours(0, 0, 0, 0)
  var todayStr = dayKey(end)

  // Align end to Sunday of the current week (ISO: Mon=0, Sun=6)
  var endDayOfWeek = (end.getDay() + 6) % 7 // 0 = Mon ... 6 = Sun
  var daysToSunday = 6 - endDayOfWeek
  var gridEnd = new Date(end.getFullYear(), end.getMonth(), end.getDate() + daysToSunday)

  var totalDays = (numWeeks || 20) * 7
  var gridStart = new Date(gridEnd.getFullYear(), gridEnd.getMonth(), gridEnd.getDate() - (totalDays - 1))

  var cells = []
  var cur = new Date(gridStart.getFullYear(), gridStart.getMonth(), gridStart.getDate())

  while (cur <= gridEnd) {
    var k = dayKey(cur)
    var isFuture = cur > end
    var dGame = daily[k] || null
    var rGames = randomByDate[k] || []
    var isToday = (k === todayStr)
    var dayOfWeek = (cur.getDay() + 6) % 7

    var dailyStatus = "none"
    var dailyGuesses = 0
    if (dGame) {
      if (dGame.win) {
        dailyStatus = dGame.guessesCount <= 3 ? "great" : "good"
        dailyGuesses = dGame.guessesCount
      } else {
        dailyStatus = "fail"
        dailyGuesses = 6
      }
    }

    var randomStatus = "none"
    var randomGuesses = 0
    if (rGames.length > 0) {
      var bestWin = 99
      var hasWin = false
      for (var r = 0; r < rGames.length; r++) {
        if (rGames[r].win) {
          hasWin = true
          if (rGames[r].guessesCount < bestWin) bestWin = rGames[r].guessesCount
        }
      }
      if (hasWin) {
        randomStatus = bestWin <= 3 ? "great" : "good"
        randomGuesses = bestWin
      } else {
        randomStatus = "fail"
        randomGuesses = 6
      }
    }

    var allStatus = dailyStatus !== "none" ? dailyStatus : randomStatus
    var totalCount = (dGame ? 1 : 0) + rGames.length

    cells.push({
      date: k,
      dayOfMonth: cur.getDate(),
      month: cur.getMonth() + 1,
      dayOfWeek: dayOfWeek,
      isFuture: isFuture,
      isToday: isToday,
      status: allStatus,
      dailyStatus: dailyStatus,
      randomStatus: randomStatus,
      allStatus: allStatus,
      dailyGuesses: dailyGuesses,
      randomGuesses: randomGuesses,
      hasDaily: !!dGame,
      dailyGame: dGame,
      randomGames: rGames,
      totalGames: totalCount
    })

    cur = new Date(cur.getFullYear(), cur.getMonth(), cur.getDate() + 1)
  }

  return cells
}

function formatShareText(game) {
  if (!game) return ""
  var header = "Wordle " + (game.id > 0 ? "#" + game.id : (game.date || "Practice")) + " " +
    (game.win ? game.guessesCount : "X") + "/6"
  var lines = [header, ""]
  var evals = game.evaluations || []
  for (var r = 0; r < evals.length; r++) {
    var row = evals[r] || []
    var emojiRow = ""
    for (var c = 0; c < row.length; c++) {
      var mark = row[c]
      if (mark === "correct") emojiRow += "🟩"
      else if (mark === "present") emojiRow += "🟨"
      else emojiRow += "⬛"
    }
    lines.push(emojiRow)
  }
  return lines.join("\n")
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    daysSinceLaunch: daysSinceLaunch,
    dayKey: dayKey,
    isGuessLength: isGuessLength,
    evaluateGuess: evaluateGuess,
    isWin: isWin,
    keyboardStates: keyboardStates,
    isStaleDaily: isStaleDaily,
    isPrevDailyKey: isPrevDailyKey,
    randomPastDate: randomPastDate,
    LAUNCH_LOCAL: LAUNCH_LOCAL,
    parseDateStr: parseDateStr,
    computeStreaks: computeStreaks,
    computeSummary: computeSummary,
    recordGame: recordGame,
    generateHeatmap: generateHeatmap,
    formatShareText: formatShareText
  }
}