// System Settings' Credits page (creditskcm.h): one searchable list, the
// projects and artists first, then every package.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.ScrollViewKCM {
    id: root

    // Every row as {section, title, detail, license, url, texts}.
    readonly property var rows: {
        const c = kcm.credits, out = [];
        for (const p of c.projects ?? [])
            out.push({section: "Built with", title: p.name, detail: p.what + ". By " + p.by + ".", license: p.license, url: p.url, texts: []});
        for (const w of c.wallpapers ?? [])
            out.push({section: "Wallpapers", title: w.name, detail: w.authors.length ? "By " + w.authors.join(", ") : "", license: w.license, url: w.url, texts: []});
        for (const a of c.acknowledgements ?? [])
            out.push({section: "Acknowledgements", title: "", detail: a, license: "", url: "", texts: []});
        for (const p of c.packages ?? [])
            out.push({section: "Software", title: p.name + " " + p.version, detail: p.vendor ? "Packaged by " + p.vendor : "", license: p.licenses.join("; "), url: p.url, texts: p.texts});
        return out;
    }

    header: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            visible: root.rows.length === 0
            text: "The credits couldn't be read."
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "Quine Linux is made from the work of thousands of people. Thank you. "
                + "Apps from Central Package carry their own credits, usually under About."
        }

        Kirigami.SearchField {
            id: search
            Layout.fillWidth: true
            placeholderText: "Search projects, people and licenses…"
        }
    }

    view: ListView {
        id: list
        clip: true
        model: {
            const q = search.text.toLowerCase();
            return q === "" ? root.rows : root.rows.filter(r => (r.title + " " + r.detail + " " + r.license).toLowerCase().includes(q));
        }

        delegate: QQC2.ItemDelegate {
            id: row
            required property var modelData
            required property int index
            // Sections by hand: ListView's don't work on a JavaScript array.
            readonly property bool first: index === 0 || list.model[index - 1]?.section !== modelData.section
            width: ListView.view.width
            hoverEnabled: false
            down: false

            contentItem: ColumnLayout {
                spacing: 0

                Kirigami.Heading {
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                    visible: row.first
                    level: 3
                    text: row.modelData.section
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: row.modelData.title
                    textFormat: Text.PlainText
                    font.bold: true
                    elide: Text.ElideRight
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: row.modelData.detail
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: row.modelData.license
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font: Kirigami.Theme.smallFont
                    opacity: 0.7
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing
                    visible: row.modelData.url !== "" || row.modelData.texts.length > 0

                    Kirigami.UrlButton {
                        visible: row.modelData.url !== ""
                        text: "Website"
                        url: row.modelData.url
                    }
                    Repeater {
                        model: row.modelData.texts
                        Kirigami.UrlButton {
                            required property string modelData
                            text: modelData.split("/").pop()
                            url: "file://" + modelData
                        }
                    }
                }
            }
        }
    }
}
