// System Settings' App Updates page (appupdateskcm.h): whether apps update
// when they're opened, for everyone, and exceptions for single apps.
// Applying asks for an administrator's password.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.ScrollViewKCM {
    id: root

    header: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            visible: kcm.error !== ""
            text: kcm.error
        }

        QQC2.CheckBox {
            text: "Update apps when they're opened"
            checked: kcm.updateOnLaunch
            onToggled: kcm.updateOnLaunch = checked
        }

        QQC2.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit * 2
            wrapMode: Text.Wrap
            opacity: 0.7
            text: "Opening an app first checks for a newer version and, if there is one, installs it, "
                + "showing \"Updating <App>…\" with a Skip button. Otherwise apps update only from "
                + "Central Package or System Update. This applies to everyone who uses this computer."
        }

        Kirigami.Heading {
            Layout.topMargin: Kirigami.Units.largeSpacing
            level: 4
            text: "Exceptions"
        }

        Kirigami.SearchField {
            id: search
            Layout.fillWidth: true
            placeholderText: "Search apps…"
        }
    }

    view: ListView {
        id: list
        clip: true
        model: kcm.apps.filter(app => search.text === ""
            || app.name.toLowerCase().includes(search.text.toLowerCase())
            || app.id.toLowerCase().includes(search.text.toLowerCase()))

        delegate: QQC2.ItemDelegate {
            id: row
            required property var modelData
            width: ListView.view.width
            hoverEnabled: false
            down: false

            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon {
                    source: row.modelData.icon
                    fallback: "application-x-executable"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: row.modelData.name
                        elide: Text.ElideRight
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        visible: row.modelData.id !== row.modelData.name
                        text: row.modelData.id
                        elide: Text.ElideRight
                        font: Kirigami.Theme.smallFont
                        opacity: 0.7
                    }
                }

                QQC2.ComboBox {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 11
                    model: [
                        kcm.updateOnLaunch ? "As above: updates" : "As above: doesn't",
                        "Always updates",
                        "Never updates",
                    ]
                    currentIndex: row.modelData.mode
                    onActivated: index => kcm.setAppMode(row.modelData.id, index)
                }
            }
        }

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 4
            visible: list.count === 0
            text: search.text === "" ? "No Flatpak apps are installed" : "No apps match"
        }
    }

    footer: QQC2.BusyIndicator {
        visible: kcm.saving
        running: kcm.saving
    }
}
