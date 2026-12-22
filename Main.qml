import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "io.github.fbal98.t3-environments"
  ipcTarget: "io.github.fbal98.t3-environments"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var environments: []
  property string errorCode: ""
  property string errorText: ""
  property bool launcherReady: false
  property string pendingId: ""
  property bool pendingValue: false
  property int cursor: -1

  readonly property color ink: Color.foreground
  readonly property color muted: Qt.rgba(ink.r, ink.g, ink.b, 0.62)
  readonly property color line: Qt.rgba(ink.r, ink.g, ink.b, 0.14)
  readonly property bool unreachable: errorCode === "unreachable"
  readonly property var columns: [0.40, 0.23, 0.22, 0.15]
  readonly property string runtime: setting("appBinary", "")
  readonly property string script: Qt.resolvedUrl("t3-env").toString().replace("file://", "")

  function run(args) {
    if (helper.running) return false
    helper.command = ["env", "T3_ENV_APP=" + runtime, "bash", script].concat(args)
    helper.running = true
    return true
  }
  function refresh() { run(["status"]) }
  function flip(env) {
    if (!env || env.local || pendingId !== "") return
    // A background refresh may be running; the switch goes out as soon as it ends.
    pendingValue = !env.enabled
    pendingId = env.id
    errorText = ""
    sendPending()
  }
  function sendPending() {
    if (run(["set", pendingId, pendingValue ? "on" : "off"])) helper.switching = true
  }
  function isOn(env) { return pendingId === env.id ? pendingValue : env.enabled }
  function phaseText(env) {
    if (pendingId === env.id) return pendingValue ? "Switching on" : "Switching off"
    return ({off: "Off", connected: "Connected", available: "Connecting", connecting: "Connecting", backoff: "Retrying", offline: "Offline", blocked: "Needs attention"})[env.phase] || "Unknown"
  }
  function phaseColor(env) {
    if (pendingId === env.id || !env.enabled) return muted
    if (env.phase === "connected") return Color.accent
    return env.phase === "blocked" ? Color.urgent : muted
  }
  function receive(text) {
    var reply
    try { reply = JSON.parse(text) } catch (e) { reply = {ok: false, code: "helper", message: "The T3 Code helper did not run."} }
    if (reply.launcherReady !== undefined) launcherReady = reply.launcherReady
    if (reply.ok) {
      if (reply.environments) { environments = reply.environments; errorCode = ""; errorText = "" }
      if (cursor < 0) cursor = Math.max(0, environments.findIndex(env => !env.local))
    } else {
      errorCode = reply.code
      errorText = reply.message
      if (unreachable) environments = []
    }
  }

  onOpenedChanged: if (opened) { errorText = ""; cursor = -1; refresh() }

  Process {
    id: helper
    property bool switching: false
    stdout: StdioCollector { id: output }
    onExited: {
      root.receive(output.text)
      if (switching) { switching = false; root.pendingId = "" }
      else if (root.pendingId !== "") Qt.callLater(root.sendPending)
    }
  }
  Timer { interval: 2000; repeat: true; running: root.opened; onTriggered: root.refresh() }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰒍"
    tooltipText: "T3 environments"
    onPressed: root.toggle()
  }

  component Cell : Text {
    property int column: 0
    width: matrix.width * root.columns[column] - (column === 0 ? Style.space(12) : 0)
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keys
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: direction => root.switchPanel(direction)
      onMoveRequested: (dx, dy) => root.cursor = Math.max(0, Math.min(root.environments.length - 1, root.cursor + dy))
      onActivateRequested: root.flip(root.environments[root.cursor])

      Column {
        id: content
        width: parent.width
        spacing: Style.space(12)

        Text {
          text: "T3 environments"
          textFormat: Text.PlainText
          color: root.ink
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }

        Rectangle {
          id: matrix
          visible: root.environments.length > 0
          width: parent.width
          height: grid.height + 2
          color: "transparent"
          border.width: 1
          border.color: root.line
          radius: Style.cornerRadius

          Column {
            id: grid
            y: 1
            width: parent.width

            Item {
              width: parent.width
              height: Style.space(30)
              Row {
                x: Style.space(12)
                height: parent.height
                Repeater {
                  model: ["Environment", "Route", "Status", "On"]
                  Cell { required property int index; required property string modelData; column: index; text: modelData; color: root.muted; font.pixelSize: Style.font.caption }
                }
              }
            }

            Repeater {
              model: root.environments
              Item {
                id: entry
                required property var modelData
                required property int index
                width: grid.width
                height: Style.space(44)
                Rectangle { width: parent.width; height: 1; color: root.line }
                Rectangle {
                  anchors.fill: parent
                  anchors.topMargin: 1
                  visible: root.cursor === entry.index
                  color: Style.hoverFillFor(root.ink, Color.accent)
                }
                Row {
                  x: Style.space(12)
                  height: parent.height
                  Cell { column: 0; text: entry.modelData.label; opacity: root.isOn(entry.modelData) ? 1 : 0.6 }
                  Cell { column: 1; text: entry.modelData.route; color: root.muted }
                  Cell { column: 2; text: root.phaseText(entry.modelData); color: root.phaseColor(entry.modelData) }
                }
                ToggleSwitch {
                  x: matrix.width * 0.85
                  anchors.verticalCenter: parent.verticalCenter
                  visible: !entry.modelData.local
                  interactive: false
                  cursorRing: false
                  checked: root.isOn(entry.modelData)
                  busy: root.pendingId === entry.modelData.id
                }
                Cell { x: matrix.width * 0.85; column: 3; visible: entry.modelData.local; text: "Always"; color: root.muted; font.pixelSize: Style.font.caption }
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: entry.modelData.local ? Qt.ArrowCursor : Qt.PointingHandCursor
                  onPositionChanged: root.cursor = entry.index
                  onClicked: root.flip(entry.modelData)
                  Accessible.role: Accessible.CheckBox
                  Accessible.name: entry.modelData.label
                  Accessible.checked: root.isOn(entry.modelData)
                }
              }
            }
          }
        }

        Text {
          visible: text !== ""
          width: parent.width
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          color: root.unreachable ? root.muted : Color.urgent
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          text: !root.unreachable ? root.errorText
            : root.launcherReady ? "Open or restart T3 Code from the app launcher to use this panel. Restarting stops running agents."
            : "T3 Code needs a local control port for this panel. While T3 Code is open, any program running on this computer could use that port to control it."
        }

        Button {
          visible: root.unreachable && !root.launcherReady
          text: "Allow panel control"
          bordered: true
          focusable: true
          onClicked: root.run(["setup"])
        }
      }
    }
  }
}
