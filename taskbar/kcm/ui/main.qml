// System Settings' Taskbar page (taskbarkcm.h): where the taskbar sits and
// which widgets it holds. Every change applies at once.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: root

    // Refresh when the page is shown again, in case the taskbar changed.
    Component.onCompleted: kcm.refresh()

    header: ColumnLayout {
        spacing: 0

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            type: Kirigami.MessageType.Error
            visible: kcm.error !== ""
            text: kcm.error
            actions: Kirigami.Action {
                text: "Try Again"
                icon.name: "view-refresh"
                onTriggered: kcm.refresh()
            }
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            type: Kirigami.MessageType.Warning
            visible: kcm.extraPanels.length > 0
            text: kcm.extraPanels.length === 1
                ? "There's a second taskbar, at the " + kcm.extraPanels[0].location + " of the screen."
                : "There are " + kcm.extraPanels.length + " extra taskbars."
            actions: Kirigami.Action {
                text: kcm.extraPanels.length === 1 ? "Remove It" : "Remove Them"
                icon.name: "edit-delete-remove"
                onTriggered: {
                    // Copied first: each removal refreshes extraPanels.
                    const ids = kcm.extraPanels.map(p => p.id);
                    for (const id of ids) {
                        kcm.removePanel(id);
                    }
                }
            }
        }
    }

    Kirigami.FormLayout {
        enabled: kcm.location !== ""

        QQC2.ButtonGroup {
            id: positionGroup
        }

        RowLayout {
            Kirigami.FormData.label: "Position:"

            Repeater {
                model: [
                    { value: "bottom", text: "Bottom" },
                    { value: "top", text: "Top" },
                    { value: "left", text: "Left" },
                    { value: "right", text: "Right" },
                ]
                delegate: QQC2.RadioButton {
                    required property var modelData
                    text: modelData.text
                    checked: kcm.location === modelData.value
                    QQC2.ButtonGroup.group: positionGroup
                    onToggled: if (checked) kcm.setLocation(modelData.value)
                }
            }
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        ColumnLayout {
            Kirigami.FormData.label: "On the taskbar:"
            Kirigami.FormData.labelAlignment: Qt.AlignTop
            Layout.minimumWidth: Kirigami.Units.gridUnit * 20
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: kcm.widgets
                delegate: RowLayout {
                    id: row
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: row.modelData.icon
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    QQC2.Label {
                        text: row.modelData.name
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.ToolButton {
                        icon.name: kcm.location === "left" || kcm.location === "right" ? "go-up" : "go-previous"
                        enabled: row.index > 0
                        display: QQC2.AbstractButton.IconOnly
                        text: "Move earlier"
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        onClicked: kcm.moveWidget(row.modelData.id, row.index - 1)
                    }
                    QQC2.ToolButton {
                        icon.name: kcm.location === "left" || kcm.location === "right" ? "go-down" : "go-next"
                        enabled: row.index < kcm.widgets.length - 1
                        display: QQC2.AbstractButton.IconOnly
                        text: "Move later"
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        onClicked: kcm.moveWidget(row.modelData.id, row.index + 1)
                    }
                    QQC2.ToolButton {
                        icon.name: "list-remove"
                        display: QQC2.AbstractButton.IconOnly
                        text: "Remove " + row.modelData.name
                        QQC2.ToolTip.text: text
                        QQC2.ToolTip.visible: hovered
                        onClicked: kcm.removeWidget(row.modelData.id)
                    }
                }
            }

            QQC2.Label {
                visible: kcm.widgets.length === 0
                text: "Nothing yet."
                opacity: 0.7
            }
        }

        RowLayout {
            Kirigami.FormData.label: "Add:"
            visible: kcm.available.length > 0

            QQC2.ComboBox {
                id: addChoice
                model: kcm.available
                textRole: "name"
                valueRole: "type"
                Layout.minimumWidth: Kirigami.Units.gridUnit * 12
            }
            QQC2.Button {
                text: "Add"
                icon.name: "list-add"
                enabled: addChoice.currentIndex >= 0
                onClicked: kcm.addWidget(addChoice.currentValue)
            }
        }
    }
}
