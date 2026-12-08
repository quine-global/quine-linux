// quine-update's window (overlay/usr/bin/quine-update is its backend,
// `backend` here): what update-check last found, the one thing to do about
// it, and uupd's log while it runs.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard

Kirigami.ApplicationWindow {
    id: root

    title: "System Update"
    width: Kirigami.Units.gridUnit * 30
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 20
    minimumHeight: Kirigami.Units.gridUnit * 24
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.ToolBar

    Connections {
        target: backend
        function onNotify(text) { root.showPassiveNotification(text, "long") }
        function onDetailsReady(text) { detailsText.text = text; detailsDialog.open() }
        function onRaiseWindow() { root.show(); root.raise(); root.requestActivate() }
    }

    pageStack.initialPage: Kirigami.ScrollablePage {
        title: "System Update"

        actions: [
            Kirigami.Action {
                text: "Check for Updates"
                icon.name: "view-refresh"
                enabled: !backend.updating && !backend.checking
                onTriggered: backend.check()
            },
            Kirigami.Action {
                text: "Details"
                icon.name: "documentinfo"
                displayHint: Kirigami.DisplayHint.AlwaysHide
                onTriggered: backend.details()
            }
        ]

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: backend.problem !== ""
                type: Kirigami.MessageType.Warning
                text: backend.problem
            }

            // What's going on, big, with the one thing to do about it.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.largeSpacing

                QQC2.BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: Kirigami.Units.iconSizes.enormous
                    implicitHeight: implicitWidth
                    visible: backend.updating || backend.checking
                    running: visible
                }
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: Kirigami.Units.iconSizes.enormous
                    implicitHeight: implicitWidth
                    visible: !backend.updating && !backend.checking
                    source: backend.state === "staged" ? "system-reboot-update"
                          : backend.state === "current" ? "update-none"
                          : "system-software-update"
                }
                Kirigami.Heading {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    level: 1
                    text: backend.updating ? "Updating…"
                        : backend.checking ? "Checking for updates…"
                        : backend.state === "staged" ? "Restart to finish updating"
                        : backend.state === "available" ? "An update is available"
                        : backend.state === "current" ? "Quine Linux is up to date"
                        : "Not checked yet"
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    opacity: 0.7
                    visible: text !== ""
                    text: backend.updating
                        ? (backend.step || "You can close this window: the update keeps going.")
                        : backend.checking ? ""
                        : backend.state === "staged" ? "Version " + backend.newVersion + " is downloaded."
                        : backend.state === "available"
                            ? "Version " + backend.newVersion + (backend.newBuilt ? ", built " + backend.newBuilt : "") + "."
                        : backend.state === "current" && backend.rejected
                            ? "A version this computer rolled back from isn't offered again."
                        : ""
                }
                QQC2.Button {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !backend.updating && !backend.checking
                    highlighted: backend.state === "available" || backend.state === "staged"
                    icon.name: backend.state === "staged" ? "system-reboot"
                             : backend.state === "available" ? "system-software-update"
                             : "view-refresh"
                    text: backend.state === "staged" ? "Restart"
                        : backend.state === "available" ? "Update Now"
                        : "Check for Updates"
                    onClicked: {
                        if (backend.state === "staged") restartDialog.open()
                        else if (backend.state === "available") backend.updateNow()
                        else backend.check()
                    }
                }
                QQC2.Button {
                    // Up to date: uupd still updates Flatpak apps, Homebrew
                    // and distroboxes.
                    Layout.alignment: Qt.AlignHCenter
                    flat: true
                    visible: !backend.updating && !backend.checking
                             && backend.state !== "available" && backend.state !== "staged"
                    text: "Update Apps Now"
                    onClicked: backend.updateNow()
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: "Flatpak apps, Homebrew and distroboxes, and the system if there's a new version"
                }
            }

            FormCard.FormCard {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit

                FormCard.FormTextDelegate {
                    text: "This computer runs"
                    description: backend.currentVersion || "…"
                }
                FormCard.FormDelegateSeparator {}
                FormCard.FormTextDelegate {
                    text: "Last checked"
                    description: backend.checked || "Not since this computer started"
                }
                FormCard.FormDelegateSeparator { visible: rollbackRow.visible }
                FormCard.FormTextDelegate {
                    id: rollbackRow
                    visible: backend.previousVersion !== "" && !backend.updating
                    text: "Previous version"
                    description: backend.previousVersion
                    trailing: QQC2.Button {
                        text: "Roll Back…"
                        icon.name: "edit-undo"
                        onClicked: rollbackDialog.open()
                    }
                }
            }

            // uupd's log, while and after it runs.
            FormCard.FormHeader {
                visible: backend.log !== ""
                title: "Log"
            }
            QQC2.ScrollView {
                id: logView
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 12
                visible: backend.log !== ""
                QQC2.TextArea {
                    readOnly: true
                    wrapMode: Text.WrapAnywhere
                    font.family: "monospace"
                    text: backend.log
                    onTextChanged: cursorPosition = length
                }
            }
        }
    }

    Kirigami.PromptDialog {
        id: restartDialog
        title: "Restart now?"
        subtitle: "Quine Linux restarts into the new version. Open apps are asked to close first."
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: "Restart"
            icon.name: "system-reboot"
            onTriggered: { restartDialog.close(); backend.restart() }
        }
    }

    Kirigami.PromptDialog {
        id: rollbackDialog
        title: "Roll back and restart?"
        subtitle: "This computer goes back to version " + backend.previousVersion
                  + " and restarts now. The version you leave isn't installed again."
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: "Roll Back"
            icon.name: "edit-undo"
            onTriggered: { rollbackDialog.close(); backend.rollback() }
        }
    }

    Kirigami.Dialog {
        id: detailsDialog
        title: "rpm-ostree status"
        preferredWidth: Kirigami.Units.gridUnit * 40
        preferredHeight: Kirigami.Units.gridUnit * 25
        standardButtons: Kirigami.Dialog.Close
        QQC2.TextArea {
            id: detailsText
            readOnly: true
            wrapMode: Text.NoWrap
            font.family: "monospace"
        }
    }
}
