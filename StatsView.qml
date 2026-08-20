// Wordle Statistics & History View: summary KPIs, guess distribution,
// GitHub-style activity heatmap, and per-day game replay inspector.
import QtQuick
import QtQuick.Layouts
import qs.Commons
import "Logic.js" as Logic

Item {
  id: statsView

  required property QtObject host
  readonly property var historyData: (host && host.history) ? host.history : ({ daily: {}, random: [], summary: {} })
  property string filterMode: "daily"   // "daily" | "random" | "all"

  // Replay Inspector state
  property var selectedCell: null
  property var selectedGame: null
  property int selectedSubIndex: 0
  property string copyFeedback: ""

  implicitWidth: parent ? parent.width : Style.space(380)
  implicitHeight: mainColumn.childrenRect.height

  readonly property var summary: (historyData && historyData.summary) ? historyData.summary : ({})
  readonly property var heatmapCells: Logic.generateHeatmap(historyData, 20, new Date())

  function openReplay(cell) {
    selectedCell = cell
    selectedSubIndex = 0
    if (cell.dailyGame) {
      selectedGame = cell.dailyGame
    } else if (cell.randomGames && cell.randomGames.length > 0) {
      selectedGame = cell.randomGames[0]
    } else {
      selectedGame = null
    }
  }

  function closeReplay() {
    selectedCell = null
    selectedGame = null
    selectedSubIndex = 0
    copyFeedback = ""
  }

  function selectSubGame(idx) {
    selectedSubIndex = idx
    if (idx === 0 && selectedCell.dailyGame) {
      selectedGame = selectedCell.dailyGame
    } else {
      var rIdx = selectedCell.dailyGame ? (idx - 1) : idx
      if (selectedCell.randomGames && selectedCell.randomGames[rIdx]) {
        selectedGame = selectedCell.randomGames[rIdx]
      }
    }
  }

  function copyCurrentGame() {
    if (!selectedGame) return
    var text = Logic.formatShareText(selectedGame)
    if (host && host.copyToClipboard) {
      host.copyToClipboard(text)
    }
    copyFeedback = "Copied!"
    copyTimer.restart()
  }

  Timer {
    id: copyTimer
    interval: 2200
    repeat: false
    onTriggered: statsView.copyFeedback = ""
  }

  Column {
    id: mainColumn
    width: parent.width
    spacing: Style.space(12)

    // =========================================================================
    // VIEW 1: REPLAY INSPECTOR (when a day is selected)
    // =========================================================================
    Column {
      id: replayColumn
      width: parent.width
      spacing: Style.space(10)
      visible: statsView.selectedGame !== null

      // Replay Navigation Header
      Item {
        width: parent.width
        height: Style.space(28)

        // Left: Back button
        Rectangle {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          height: Style.space(26)
          width: backRow.implicitWidth + Style.space(16)
          radius: Style.space(13)
          color: backArea.containsMouse ? Util.alpha(host.foreground, 0.15) : Util.alpha(host.foreground, 0.08)

          Row {
            id: backRow
            anchors.centerIn: parent
            spacing: Style.space(4)
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: "←"
              color: host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
            Text {
              id: backText
              anchors.verticalCenter: parent.verticalCenter
              text: "Stats"
              color: host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          MouseArea {
            id: backArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: statsView.closeReplay()
          }
        }

        // Center: Date and puzzle badge
        Text {
          anchors.centerIn: parent
          text: {
            if (!statsView.selectedGame) return ""
            var d = statsView.selectedGame.date || ""
            var idStr = statsView.selectedGame.id > 0 ? " #" + statsView.selectedGame.id : ""
            var mStr = statsView.selectedGame.mode === "daily" ? "Daily" : "Practice"
            return d + " • " + mStr + idStr
          }
          color: host.foreground
          font.family: host.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          elide: Text.ElideMiddle
          maximumLineCount: 1
        }

        // Right: Share / Copy button
        Rectangle {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          height: Style.space(26)
          width: copyRow.implicitWidth + Style.space(16)
          radius: Style.space(13)
          color: copyFeedback !== ""
            ? host.themeGreen
            : (copyArea.containsMouse ? Util.alpha(host.foreground, 0.15) : Util.alpha(host.foreground, 0.08))

          Row {
            id: copyRow
            anchors.centerIn: parent
            spacing: Style.space(4)
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: copyFeedback !== "" ? "✓" : "📋"
              color: copyFeedback !== "" ? host.textOnCorrect : host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: copyFeedback !== "" ? copyFeedback : "Copy"
              color: copyFeedback !== "" ? host.textOnCorrect : host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          MouseArea {
            id: copyArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: statsView.copyCurrentGame()
          }
        }
      }

      // Multi-game switcher for that day (if played multiple games on same day)
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(4)
        visible: statsView.selectedCell && statsView.selectedCell.totalGames > 1

        Repeater {
          model: {
            if (!statsView.selectedCell) return []
            var items = []
            if (statsView.selectedCell.dailyGame) items.push("Daily")
            var rg = statsView.selectedCell.randomGames || []
            for (var i = 0; i < rg.length; i++) {
              items.push("Practice " + (i + 1))
            }
            return items
          }

          delegate: Rectangle {
            required property int index
            required property string modelData

            width: subGameText.implicitWidth + Style.space(14)
            height: Style.space(22)
            radius: Style.space(11)
            color: statsView.selectedSubIndex === index
              ? Util.alpha(host.foreground, 0.2)
              : Util.alpha(host.foreground, 0.05)

            Text {
              id: subGameText
              anchors.centerIn: parent
              text: modelData
              color: statsView.selectedSubIndex === index ? host.foreground : host.dim
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: statsView.selectedSubIndex === index
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: statsView.selectSubGame(index)
            }
          }
        }
      }

      // Replay Wordle Grid (Tile Matrix)
      Column {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(4)

        Repeater {
          model: statsView.selectedGame ? (statsView.selectedGame.guesses || []) : []

          delegate: Row {
            id: replayRow
            required property int index
            required property string modelData
            readonly property var rowEval: (statsView.selectedGame && statsView.selectedGame.evaluations)
              ? (statsView.selectedGame.evaluations[index] || [])
              : []
            spacing: Style.space(4)

            Repeater {
              model: 5

              delegate: Rectangle {
                required property int index
                readonly property string letter: String(replayRow.modelData || "").charAt(index)
                readonly property string mark: String(replayRow.rowEval[index] || "absent")

                width: Style.space(36)
                height: Style.space(36)
                radius: Style.space(4)
                color: host.fillColorFor(mark)

                Text {
                  anchors.centerIn: parent
                  text: letter
                  color: host.textColorFor(mark)
                  font.family: host.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                }
              }
            }
          }
        }
      }

      // Result summary line
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: {
          if (!statsView.selectedGame) return ""
          var sol = statsView.selectedGame.solution || ""
          var win = statsView.selectedGame.win
          var gc = statsView.selectedGame.guessesCount || 0
          if (win) {
            return "Solved in " + gc + (gc === 1 ? " guess!" : " guesses!") + (sol ? " (" + sol + ")" : "")
          } else {
            return "Word was " + sol + " (Failed)"
          }
        }
        color: statsView.selectedGame && statsView.selectedGame.win ? host.tileCorrect : host.tilePresent
        font.family: host.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }
    }

    // =========================================================================
    // VIEW 2: STATS DASHBOARD & HEATMAP (Default Overview)
    // =========================================================================
    Column {
      id: dashboardColumn
      width: parent.width
      spacing: Style.space(12)
      visible: statsView.selectedGame === null

      // Filter Switcher: [ Daily ] [ Practice ] [ All ]
      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        height: Style.space(26)
        width: filterRow.implicitWidth + Style.space(4)
        radius: Style.space(13)
        color: Util.alpha(host.foreground, 0.06)
        border.width: 1
        border.color: Util.alpha(host.foreground, 0.1)

        Row {
          id: filterRow
          anchors.centerIn: parent
          spacing: Style.space(2)

          Repeater {
            model: [
              { id: "daily", label: "Daily" },
              { id: "random", label: "Practice" },
              { id: "all", label: "All" }
            ]

            delegate: Rectangle {
              required property var modelData
              width: pillText.implicitWidth + Style.space(14)
              height: Style.space(22)
              radius: Style.space(11)
              color: statsView.filterMode === modelData.id
                ? Util.alpha(host.foreground, 0.18)
                : "transparent"

              Text {
                id: pillText
                anchors.centerIn: parent
                text: modelData.label
                color: statsView.filterMode === modelData.id ? host.foreground : host.dim
                font.family: host.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: statsView.filterMode === modelData.id
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: statsView.filterMode = modelData.id
              }
            }
          }
        }
      }

      // Top KPI Metric Cards (4 items side by side)
      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        // KPI 1: Played
        Rectangle {
          Layout.fillWidth: true
          height: Style.space(56)
          radius: Style.space(6)
          color: Util.alpha(host.foreground, 0.05)

          Column {
            anchors.centerIn: parent
            spacing: Style.space(2)
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: {
                if (statsView.filterMode === "daily") return String(statsView.summary.playedDaily || 0)
                if (statsView.filterMode === "random") return String(statsView.summary.playedRandom || 0)
                return String(statsView.summary.playedTotal || 0)
              }
              color: host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: "Played"
              color: host.dim
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        // KPI 2: Win %
        Rectangle {
          Layout.fillWidth: true
          height: Style.space(56)
          radius: Style.space(6)
          color: Util.alpha(host.foreground, 0.05)

          Column {
            anchors.centerIn: parent
            spacing: Style.space(2)
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: {
                if (statsView.filterMode === "daily") return (statsView.summary.winRateDaily || 0) + "%"
                if (statsView.filterMode === "random") return (statsView.summary.winRateRandom || 0) + "%"
                return (statsView.summary.winRateTotal || 0) + "%"
              }
              color: host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: "Win %"
              color: host.dim
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        // KPI 3: Streak / Avg
        Rectangle {
          Layout.fillWidth: true
          height: Style.space(56)
          radius: Style.space(6)
          color: Util.alpha(host.foreground, 0.05)

          Column {
            anchors.centerIn: parent
            spacing: Style.space(2)
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: {
                if (statsView.filterMode === "daily") return String(statsView.summary.currentDailyStreak || 0)
                if (statsView.filterMode === "random") return String(statsView.summary.avgGuessesRandom || "0.0")
                return String(statsView.summary.avgGuessesTotal || "0.0")
              }
              color: host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: statsView.filterMode === "daily" ? "Streak" : "Avg Guess"
              color: host.dim
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        // KPI 4: Max Streak / Won / Streak
        Rectangle {
          Layout.fillWidth: true
          height: Style.space(56)
          radius: Style.space(6)
          color: Util.alpha(host.foreground, 0.05)

          Column {
            anchors.centerIn: parent
            spacing: Style.space(2)
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: {
                if (statsView.filterMode === "daily") return String(statsView.summary.maxDailyStreak || 0)
                if (statsView.filterMode === "random") return String(statsView.summary.wonRandom || 0)
                return String(statsView.summary.currentDailyStreak || 0)
              }
              color: host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: statsView.filterMode === "daily" ? "Max Streak" : (statsView.filterMode === "random" ? "Won" : "Streak")
              color: host.dim
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }

      // Guess Distribution Chart
      Column {
        id: distCol
        width: parent.width
        spacing: Style.space(4)

        Text {
          text: "GUESS DISTRIBUTION"
          color: host.foreground
          font.family: host.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          font.letterSpacing: 0.8
        }

        readonly property var dist: {
          if (statsView.filterMode === "random") return statsView.summary.distributionRandom || {}
          if (statsView.filterMode === "all") return statsView.summary.distributionTotal || {}
          return statsView.summary.distributionDaily || {}
        }
        readonly property int maxDist: {
          var m = 1
          for (var i = 1; i <= 6; i++) {
            var v = dist[String(i)] || 0
            if (v > m) m = v
          }
          return m
        }

        Repeater {
          model: [1, 2, 3, 4, 5, 6]

          delegate: RowLayout {
            required property int modelData
            readonly property int count: distCol.dist[String(modelData)] || 0
            width: parent.width
            spacing: Style.space(6)

            Text {
              text: String(modelData)
              color: host.foreground
              font.family: host.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              Layout.preferredWidth: Style.space(12)
              horizontalAlignment: Text.AlignHCenter
            }

            Rectangle {
              id: barTrack
              Layout.fillWidth: true
              height: Style.space(16)
              radius: Style.space(3)
              color: Util.alpha(host.foreground, 0.06)

              Rectangle {
                id: barFill
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: count > 0
                  ? Math.max(Style.space(18), barTrack.width * (count / distCol.maxDist))
                  : 0
                visible: count > 0
                radius: Style.space(3)
                color: host.themeGreen

                Text {
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(5)
                  anchors.verticalCenter: parent.verticalCenter
                  text: String(count)
                  color: host.textOnCorrect
                  font.family: host.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }

              Text {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(5)
                anchors.verticalCenter: parent.verticalCenter
                visible: count === 0
                text: "0"
                color: host.dim
                font.family: host.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }

      // GitHub-Style Activity Calendar Heatmap
      Column {
        width: parent.width
        spacing: Style.space(6)

        RowLayout {
          width: parent.width

          Text {
            text: "ACTIVITY HEATMAP"
            color: host.foreground
            font.family: host.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 0.8
            Layout.alignment: Qt.AlignVCenter
          }

          Item { Layout.fillWidth: true }

          // Legend (With perfect vertical centering)
          Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: Style.space(8)

            Row {
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(4)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(8)
                height: Style.space(8)
                radius: 2
                color: host.themeGreen
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "1-3"
                color: host.dim
                font.pixelSize: Style.font.caption
                font.family: host.fontFamily
              }
            }

            Row {
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(4)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(8)
                height: Style.space(8)
                radius: 2
                color: host.themeYellow
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "4-6"
                color: host.dim
                font.pixelSize: Style.font.caption
                font.family: host.fontFamily
              }
            }

            Row {
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(4)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(8)
                height: Style.space(8)
                radius: 2
                color: "#e06c75"
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Fail"
                color: host.dim
                font.pixelSize: Style.font.caption
                font.family: host.fontFamily
              }
            }
          }
        }

        // 20-week Heatmap Grid (7 rows Mon-Sun x 20 cols) - full width stretch
        Row {
          id: heatmapGrid
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(4)

          // Day labels on left (Mon, Wed, Fri)
          Column {
            spacing: Style.space(4)
            Repeater {
              model: ["M", "", "W", "", "F", "", ""]
              delegate: Item {
                required property string modelData
                width: Style.space(12)
                height: Style.space(14)
                Text {
                  anchors.centerIn: parent
                  text: modelData
                  color: host.dim
                  font.family: host.fontFamily
                  font.pixelSize: 8
                }
              }
            }
          }

          // 20 Columns spanning full width
          Repeater {
            model: 20 // 20 weeks

            delegate: Column {
              id: weekCol
              required property int index
              readonly property int weekIdx: index
              spacing: Style.space(4)

              Repeater {
                model: 7 // 7 days (Mon..Sun)

                delegate: Rectangle {
                  required property int index
                  readonly property int dayIdx: index
                  readonly property int cellIndex: weekCol.weekIdx * 7 + dayIdx
                  readonly property var cell: (statsView.heatmapCells && statsView.heatmapCells[cellIndex])
                    ? statsView.heatmapCells[cellIndex]
                    : null

                  readonly property string cellState: {
                    if (!cell || cell.isFuture) return "future"
                    if (statsView.filterMode === "daily") return String(cell.dailyStatus || "none")
                    if (statsView.filterMode === "random") return String(cell.randomStatus || "none")
                    return String(cell.allStatus || "none")
                  }

                  readonly property bool hasGame: cellState === "great" || cellState === "good" || cellState === "fail"

                  width: Style.space(14)
                  height: Style.space(14)
                  radius: Style.space(3)

                  color: {
                    if (cellState === "future") return "transparent"
                    if (cellState === "great") return host.themeGreen
                    if (cellState === "good") return host.themeYellow
                    if (cellState === "fail") return "#e06c75"
                    return Util.alpha(host.foreground, 0.08)
                  }

                  border.width: cell && cell.isToday ? 1 : 0
                  border.color: host.foreground

                  opacity: cellMouseArea.containsMouse ? 0.75 : 1.0

                  MouseArea {
                    id: cellMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: hasGame ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                      if (hasGame && cell) {
                        statsView.openReplay(cell)
                      }
                    }
                  }
                }
              }
            }
          }
        }

        Text {
          width: parent.width
          wrapMode: Text.WordWrap
          horizontalAlignment: Text.AlignHCenter
          text: "💡 Click any solved square on the heatmap for replay"
          color: host.dim
          font.family: host.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
