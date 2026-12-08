// The shutdown screen (README "The shutdown screen";
// /usr/libexec/quine-linux/shutdown-screen): on every screen, a dim over
// everything and, in the middle, a spinner and what's happening.
//
// Each screen's window is a layer-shell surface on the top layer: above
// windows and panels, below notifications, so KWin's "did not close"
// notification shows over it. It covers panels' reserved space too
// (exclusionZone -1).
import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import org.kde.layershell as LayerShell

QtObject {
    id: root

    // shutdown-screen's Screen: kind is "shutdown", "reboot", "logout" or
    // "" (no logout); preview is --preview.
    required property QtObject logout
    readonly property bool active: logout.kind !== ""

    // What the screens say. Kept while they fade out after a cancel.
    property string title: ""
    function updateTitle() {
        if (logout.kind === "shutdown") title = qsTr("Shutting down");
        else if (logout.kind === "reboot") title = qsTr("Restarting");
        else if (logout.kind === "logout") title = qsTr("Logging out");
    }
    Component.onCompleted: updateTitle()
    readonly property Connections kindChanges: Connections {
        target: root.logout
        function onKindChanged() { root.updateTitle() }
    }

    // After a few seconds, say what we're waiting for.
    property bool waiting: false
    readonly property Timer waitingTimer: Timer {
        interval: 5000
        running: root.active
        onRunningChanged: if (running) root.waiting = false
        onTriggered: root.waiting = true
    }

    readonly property Instantiator screens: Instantiator {
        model: Qt.application.screens

        delegate: Window {
            id: window
            required property var modelData

            screen: modelData
            LayerShell.Window.scope: "quine-shutdown-screen"
            LayerShell.Window.layer: LayerShell.Window.LayerTop
            LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                                       | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
            LayerShell.Window.exclusionZone: -1
            // Takes the keyboard when it shows, so typing doesn't go to the
            // windows under it, but gives it up to a window brought above it.
            LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
            LayerShell.Window.screenConfiguration: LayerShell.Window.ScreenFromQWindow

            color: "transparent"
            title: root.title
            // Shown while there's a logout, and while fading out after one.
            visible: root.active || dim.opacity > 0

            Rectangle {
                id: dim
                anchors.fill: parent
                color: "#0b0d12"
                opacity: root.active ? 0.78 : 0
                Behavior on opacity {
                    NumberAnimation { duration: root.active ? 250 : 400; easing.type: Easing.OutCubic }
                }
            }

            // Takes clicks (they'd do nothing behind a dim), and Esc ends a preview.
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.BusyCursor
                focus: true
                onClicked: root.logout.endPreview()
                Keys.onEscapePressed: root.logout.endPreview()
            }

            Column {
                id: middle
                anchors.centerIn: parent
                spacing: 28
                opacity: root.active ? 1 : 0
                scale: root.active ? 1 : 0.96
                Behavior on opacity { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }

                Spinner {
                    anchors.horizontalCenter: parent.horizontalCenter
                    running: window.visible
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.title
                    color: "#f2f4f8"
                    font.pointSize: 20
                    font.weight: Font.Light
                    font.letterSpacing: 0.5
                    renderType: Text.NativeRendering
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Waiting for apps to close")
                    color: "#aeb4c0"
                    font.pointSize: 11
                    renderType: Text.NativeRendering
                    opacity: root.waiting ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 600 } }
                }
            }

            Text {
                anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 32 }
                visible: root.logout.preview
                text: qsTr("Preview: press Esc or click to close")
                color: "#7d8490"
                font.pointSize: 9
            }
        }
    }

    // An arc chasing round a faint ring, growing and shrinking as it goes.
    component Spinner: Item {
        id: spinner
        property bool running: true
        readonly property real radius: 26
        readonly property real thickness: 4.5
        implicitWidth: (radius + thickness) * 2
        implicitHeight: implicitWidth

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.rgba(1, 1, 1, 0.14)
                strokeWidth: spinner.thickness
                fillColor: "transparent"
                PathAngleArc {
                    centerX: spinner.width / 2; centerY: spinner.height / 2
                    radiusX: spinner.radius; radiusY: spinner.radius
                    startAngle: 0; sweepAngle: 360
                }
            }
        }

        Shape {
            id: arcShape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            // Seconds the spinner has run. Each 1.4 s, the arc's head pulls
            // away from its tail (40° to 270°), then the tail catches up,
            // so the arc moves on 230° a cycle.
            property real t: 0
            readonly property real cycle: 1.4
            readonly property real f: (t % cycle) / cycle
            readonly property int k: Math.floor(t / cycle)
            function ease(x) { return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2 }
            readonly property real sweep: f < 0.5 ? 40 + 230 * ease(f * 2) : 270 - 230 * ease(f * 2 - 1)
            readonly property real start: (k * 230 + (f < 0.5 ? 0 : 230 * ease(f * 2 - 1))) % 360

            FrameAnimation {
                running: spinner.running
                onTriggered: arcShape.t += frameTime
            }

            ShapePath {
                strokeColor: "#f2f4f8"
                strokeWidth: spinner.thickness
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc {
                    centerX: spinner.width / 2; centerY: spinner.height / 2
                    radiusX: spinner.radius; radiusY: spinner.radius
                    startAngle: arcShape.start - 90
                    sweepAngle: arcShape.sweep
                }
            }

            // And the whole arc turns steadily, on the render thread.
            RotationAnimator on rotation {
                running: spinner.running
                from: 0; to: 360
                duration: 1600
                loops: Animation.Infinite
            }
        }
    }
}
