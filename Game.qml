// The playable Wordle board, host-agnostic. `host` is the widget root that
// owns state, fetch, and palette colors; this component only renders and
// forwards input. Used twice by Wordle.qml: inside the bar popup
// (contentWidth 0 = fill) and inside the centered full window
// (contentWidth fixed).
import QtQuick
import QtQuick.Layouts
import qs.Commons

Item {
  id: game

  required property QtObject host
  // 0 = fill parent width (popup); >0 = fixed board width (full window).
  property real contentWidth: 0
  property alias keyCatcher: keyCatcher

  implicitWidth: contentWidth > 0 ? contentWidth : Style.space(380)
  implicitHeight: column.childrenRect.height

  // Physical typing. Escape closes, Tab hops/closes per host, Enter submits,
  // Backspace deletes, letters type.
  Item {
    id: keyCatcher
    anchors.fill: parent
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Escape) {
        if (game.host.gameMode === "stats" && statsView.selectedGame !== null) {
          statsView.closeReplay()
          event.accepted = true
          return
        }
        game.host.requestClose(); event.accepted = true; return
      }
      if (game.host.gameMode === "stats") {
        return
      }
      if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
        game.host.handleTab(); event.accepted = true; return
      }
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        game.host.submitGuess(); event.accepted = true; return
      }
      if (event.key === Qt.Key_Backspace) {
        game.host.deleteLetter(); event.accepted = true; return
      }
      if (!event.modifiers || event.modifiers === Qt.ShiftModifier || event.modifiers === Qt.KeypadModifier) {
        var t = event.text
        if (t && t.length === 1 && /[a-zA-Z]/.test(t)) {
          game.host.typeLetter(t); event.accepted = true; return
        }
      }
    }
  }

  Column {
    id: column
    width: game.contentWidth > 0 ? game.contentWidth : parent.width
    spacing: Style.space(8)

    // ---- header ----------------------------------------------------------
    RowLayout {
      width: parent.width
      height: Style.space(32)
      spacing: Style.space(6)

      Text {
        text: "WORDLE"
        color: game.host.foreground
        font.family: game.host.fontFamily
        font.pixelSize: Style.font.title
        font.bold: true
        font.letterSpacing: 2.0
        Layout.alignment: Qt.AlignVCenter
      }

      // Mode Segmented Switcher: [ Daily ] [ Random ] [ Stats ]
      Rectangle {
        Layout.alignment: Qt.AlignVCenter
        height: Style.space(26)
        width: modeRow.implicitWidth + Style.space(4)
        radius: Style.space(13)
        color: Util.alpha(game.host.foreground, 0.08)
        border.width: 1
        border.color: Util.alpha(game.host.foreground, 0.12)

        Row {
          id: modeRow
          anchors.centerIn: parent
          spacing: Style.space(2)

          // Daily tab
          Rectangle {
            width: dailyText.implicitWidth + Style.space(12)
            height: Style.space(22)
            radius: Style.space(11)
            color: game.host.gameMode === "daily" ? Util.alpha(game.host.foreground, 0.18) : "transparent"

            Text {
              id: dailyText
              anchors.centerIn: parent
              text: "Daily"
              color: game.host.gameMode === "daily" ? game.host.foreground : game.host.dim
              font.family: game.host.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: game.host.gameMode === "daily"
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: game.host.setMode("daily")
            }
          }

          // Random tab
          Rectangle {
            width: randomText.implicitWidth + Style.space(12)
            height: Style.space(22)
            radius: Style.space(11)
            color: game.host.gameMode === "random" ? Util.alpha(game.host.foreground, 0.18) : "transparent"

            Text {
              id: randomText
              anchors.centerIn: parent
              text: "Random"
              color: game.host.gameMode === "random" ? game.host.foreground : game.host.dim
              font.family: game.host.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: game.host.gameMode === "random"
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: game.host.setMode("random")
            }
          }

          // Stats tab
          Rectangle {
            width: statsTabBtnText.implicitWidth + Style.space(12)
            height: Style.space(22)
            radius: Style.space(11)
            color: game.host.gameMode === "stats" ? Util.alpha(game.host.foreground, 0.18) : "transparent"

            Text {
              id: statsTabBtnText
              anchors.centerIn: parent
              text: "Stats"
              color: game.host.gameMode === "stats" ? game.host.foreground : game.host.dim
              font.family: game.host.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: game.host.gameMode === "stats"
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: game.host.setMode("stats")
            }
          }
        }
      }

      Item {
        Layout.fillWidth: true
      }

      // Reload / New Game button (Random mode only)
      Rectangle {
        id: reloadBtn
        Layout.alignment: Qt.AlignVCenter
        width: Style.space(24)
        height: Style.space(24)
        radius: Style.space(12)
        color: reloadBtnArea.containsMouse ? Util.alpha(game.host.foreground, 0.15) : "transparent"
        visible: game.host.gameMode === "random"

        Text {
          anchors.centerIn: parent
          text: "󰑐"
          color: reloadBtnArea.containsMouse ? game.host.foreground : game.host.dim
          font.family: game.host.fontFamily
          font.pixelSize: Style.font.body

          RotationAnimator on rotation {
            running: game.host.fetchingRandom && game.host.gameMode === "random"
            from: 0; to: 360
            duration: 800
            loops: Animation.Infinite
          }
        }

        MouseArea {
          id: reloadBtnArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: game.host.restartGame()
        }
      }

      Text {
        Layout.alignment: Qt.AlignVCenter
        text: game.host.idLine
        color: game.host.dim
        font.family: game.host.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
        font.letterSpacing: 0.8
        visible: game.host.gameMode !== "stats"
      }

      Rectangle {
        Layout.alignment: Qt.AlignVCenter
        width: Style.space(24)
        height: Style.space(24)
        radius: Style.space(12)
        color: closeBtnArea.containsMouse ? Util.alpha(game.host.foreground, 0.15) : "transparent"

        Text {
          anchors.centerIn: parent
          text: "✕"
          color: closeBtnArea.containsMouse ? game.host.foreground : game.host.dim
          font.family: game.host.fontFamily
          font.pixelSize: Style.font.caption
        }

        MouseArea {
          id: closeBtnArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: game.host.requestClose()
        }
      }
    }

    // ---- Stats View (visible in Stats mode) -------------------------------
    StatsView {
      id: statsView
      host: game.host
      visible: game.host.gameMode === "stats"
      width: parent.width
    }

    // ---- grid ------------------------------------------------------------
    Column {
      id: gridColumn
      visible: game.host.gameMode !== "stats"
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: game.host.tileGap

      Repeater {
        model: 6

        delegate: Row {
          id: gridRow
          required property int index
          readonly property int rowIdx: index
          spacing: game.host.tileGap

          Connections {
            target: game.host
            function onShakeRow(r) {
              if (r === gridRow.rowIdx) shakeAnim.restart()
            }
          }

          SequentialAnimation {
            id: shakeAnim
            running: false
            NumberAnimation { target: gridRow; property: "x"; to: -8; duration: 40 }
            NumberAnimation { target: gridRow; property: "x"; to: 8; duration: 40 }
            NumberAnimation { target: gridRow; property: "x"; to: -5; duration: 40 }
            NumberAnimation { target: gridRow; property: "x"; to: 5; duration: 40 }
            NumberAnimation { target: gridRow; property: "x"; to: 0; duration: 40 }
          }

          Repeater {
            model: 5

            delegate: Tile {
              row: gridRow.rowIdx
            }
          }
        }
      }
    }

    // ---- status line -----------------------------------------------------
    Text {
      visible: game.host.gameMode !== "stats"
      width: parent.width
      height: Style.space(22)
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      elide: Text.ElideRight
      text: game.host.statusText
      color: game.host.finished && !game.host.lost
        ? game.host.tileCorrect
        : (game.host.lost ? game.host.tilePresent : game.host.dim)
      font.family: game.host.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: game.host.finished
    }

    // ---- rollover banner -------------------------------------------------
    // Shown when a new daily puzzle is ready but an in-progress game from
    // just before midnight is still on the board. Tap to switch now; the
    // board hard-refreshes anyway when the grace window ends.
    Rectangle {
      visible: game.host.gameMode === "daily" && game.host.rolloverNotice !== ""
      width: parent.width
      height: Style.space(30)
      radius: Style.space(6)
      color: game.host.tileCorrect

      Text {
        anchors.centerIn: parent
        text: game.host.rolloverNotice
        color: game.host.textOnCorrect
        font.family: game.host.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: game.host.acceptDailyRollover()
      }
    }

    // ---- keyboard --------------------------------------------------------
    Column {
      id: keyboardCol
      visible: game.host.gameMode !== "stats"
      anchors.horizontalCenter: parent.horizontalCenter
      width: parent.width
      spacing: game.host.keyGap

      KeyRow {
        keys: ["Q","W","E","R","T","Y","U","I","O","P"]
      }
      KeyRow {
        keys: ["A","S","D","F","G","H","J","K","L"]
      }
      KeyRow {
        keys: ["ENTER","Z","X","C","V","B","N","M","BACKSPACE"]
      }
    }
  }

  // -------------------------------------------------------------- tile

  component Tile: Rectangle {
    id: tile
    required property int row
    required property int index
    readonly property int col: index

    readonly property string letter: {
      if (game.host.statusIndex > row) return String(game.host.rows[row] || "").charAt(col)
      if (game.host.statusIndex === row) return game.host.currentGuess.charAt(col)
      return ""
    }
    readonly property string mark: {
      if (game.host.statusIndex > row) return String((game.host.evaluations[row] || [])[col] || "absent")
      return ""
    }
    readonly property bool revealed: game.host.statusIndex > row

    width: game.host.tileSize
    height: game.host.tileSize
    implicitWidth: game.host.tileSize
    implicitHeight: game.host.tileSize
    radius: Style.space(4)
    color: game.host.fillColorFor(tile.mark)
    border.width: tile.revealed ? 0 : (tile.letter !== "" ? 2 : 1)
    border.color: tile.revealed ? "transparent"
      : (tile.letter !== "" ? game.host.foreground : game.host.tileEmptyBorder)

    Behavior on color {
      ColorAnimation { duration: 130 }
    }

    onLetterChanged: if (letter !== "" && !revealed) popAnim.restart()
    onRevealedChanged: if (revealed) flipAnim.restart()

    SequentialAnimation {
      id: popAnim
      running: false
      NumberAnimation {
        target: tile
        property: "scale"
        from: 1.12
        to: 1.0
        duration: 100
        easing.type: Easing.OutQuad
      }
    }

    SequentialAnimation {
      id: flipAnim
      running: false
      PauseAnimation { duration: tile.col * 45 }
      NumberAnimation {
        target: tile
        property: "scale"
        from: 0.72
        to: 1.0
        duration: 160
        easing.type: Easing.OutCubic
      }
    }

    Text {
      anchors.centerIn: parent
      visible: tile.letter !== ""
      text: tile.letter
      color: game.host.textColorFor(tile.mark)
      font.family: game.host.fontFamily
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }
  }

  // ---------------------------------------------------------- keyboard

  component KeyRow: RowLayout {
    id: keyRow
    required property var keys
    width: parent.width
    spacing: game.host.keyGap

    Repeater {
      model: keyRow.keys
      delegate: Key {
        required property string modelData
        label: modelData
      }
    }
  }

  component Key: Rectangle {
    id: key
    required property string label

    readonly property bool wide: label === "ENTER" || label === "BACKSPACE"
    readonly property string letter: label.length === 1 ? label : ""
    readonly property string display: letter !== "" ? letter : (label === "BACKSPACE" ? "⌫" : "Enter")

    Layout.fillWidth: !wide
    Layout.preferredWidth: wide ? Style.space(60) : Style.space(28)
    implicitHeight: game.host.keyHeight
    height: game.host.keyHeight
    radius: Style.space(5)
    color: game.host.keyFill(letter)
    opacity: keyArea.containsMouse ? 0.85 : 1.0
    border.width: letter === "" && !wide ? 1 : 0
    border.color: Util.alpha(game.host.tileEmptyBorder, 0.35)

    Text {
      anchors.centerIn: parent
      text: key.display
      color: game.host.keyTextColor(letter)
      font.family: game.host.fontFamily
      font.pixelSize: letter !== "" ? Style.font.body : Style.font.caption
      font.bold: letter !== ""
    }

    MouseArea {
      id: keyArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: game.host.pressKey(key.label)
    }
  }
}
