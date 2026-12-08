#include "taskbarkcm.h"

#include <KPluginFactory>
#include <Plasma/PluginLoader>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <QTimer>

#include <algorithm>
#include <climits>

K_PLUGIN_CLASS_WITH_JSON(TaskbarKcm, "kcm_quine_taskbar.json")

namespace
{
// What the page offers to add, in this order, with our names for them
// (Plasma's are jargon: "Icons-only Task Manager"). Only those installed
// are shown.
struct Offer {
    QString type;
    QString name;
    bool once; // at most one on the taskbar
};
const QList<Offer> &offers()
{
    static const QList<Offer> list = {
        {QStringLiteral("org.kde.plasma.kickoff"), QStringLiteral("Start menu"), true},
        {QStringLiteral("org.kde.plasma.icontasks"), QStringLiteral("Apps (pinned and open)"), true},
        {QStringLiteral("org.kde.plasma.pager"), QStringLiteral("Virtual desktops"), true},
        {QStringLiteral("org.kde.plasma.systemtray"), QStringLiteral("System tray"), true},
        {QStringLiteral("org.kde.plasma.digitalclock"), QStringLiteral("Clock"), true},
        {QStringLiteral("org.kde.plasma.showdesktop"), QStringLiteral("Show desktop"), true},
        {QStringLiteral("org.kde.plasma.minimizeall"), QStringLiteral("Minimize all windows"), true},
        {QStringLiteral("org.kde.plasma.trash"), QStringLiteral("Trash"), true},
        {QStringLiteral("org.kde.plasma.weather"), QStringLiteral("Weather"), false},
        {QStringLiteral("org.kde.plasma.systemmonitor.cpu"), QStringLiteral("CPU usage"), true},
        {QStringLiteral("org.kde.plasma.systemmonitor.memory"), QStringLiteral("Memory usage"), true},
        {QStringLiteral("org.kde.plasma.colorpicker"), QStringLiteral("Color picker"), true},
        {QStringLiteral("org.kde.plasma.panelspacer"), QStringLiteral("Spacer"), false},
        {QStringLiteral("org.kde.plasma.marginsseparator"), QStringLiteral("Separator"), false},
    };
    return list;
}

// A string as a JavaScript literal.
QString js(const QString &s)
{
    const QByteArray a = QJsonDocument(QJsonArray{s}).toJson(QJsonDocument::Compact);
    return QString::fromUtf8(a.mid(1, a.size() - 2));
}

const QStringList locations = {QStringLiteral("top"), QStringLiteral("bottom"), QStringLiteral("left"), QStringLiteral("right")};
}

TaskbarKcm::TaskbarKcm(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
{
    // Every change applies at once: no Apply or Defaults.
    setButtons(NoAdditionalButton);

    const auto applets = Plasma::PluginLoader::self()->listAppletMetaData(QString());
    for (const KPluginMetaData &md : applets) {
        m_installed.insert(md.pluginId(), {md.name(), md.iconName()});
    }
    for (const Offer &o : offers()) {
        if (m_installed.contains(o.type)) {
            m_installed[o.type].name = o.name;
        }
    }

    refresh();
}

TaskbarKcm::Info TaskbarKcm::info(const QString &type) const
{
    return m_installed.value(type, {type, QStringLiteral("plasma")});
}

QString TaskbarKcm::evaluate(const QString &script)
{
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"),
                                                       QStringLiteral("/PlasmaShell"),
                                                       QStringLiteral("org.kde.PlasmaShell"),
                                                       QStringLiteral("evaluateScript"));
    call << script;
    const QDBusMessage reply = QDBusConnection::sessionBus().call(call);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
        m_error = QStringLiteral("Couldn't reach the desktop shell: %1").arg(reply.errorMessage());
        return {};
    }
    m_error.clear();
    return reply.arguments().first().toString();
}

void TaskbarKcm::refresh()
{
    // The taskbar is the panel with the app list (the task manager), or the
    // first panel if none has one.
    const QString out = evaluate(QStringLiteral(R"(
        print(JSON.stringify(panels().map(p => ({
            id: p.id,
            location: p.location,
            widgets: p.widgets().map(w => ({id: w.id, type: w.type, index: w.index}))
        }))));
    )"));

    m_panel = -1;
    m_location.clear();
    m_widgets.clear();
    m_extraPanels.clear();

    if (!out.isNull()) {
        const QJsonArray panels = QJsonDocument::fromJson(out.trimmed().toUtf8()).array();
        int taskbar = panels.isEmpty() ? -1 : 0;
        for (int i = 0; i < panels.size(); ++i) {
            const auto ws = panels[i].toObject()[QStringLiteral("widgets")].toArray();
            const bool hasTasks = std::any_of(ws.begin(), ws.end(), [](const QJsonValue &w) {
                const QString t = w.toObject()[QStringLiteral("type")].toString();
                return t == QLatin1String("org.kde.plasma.icontasks") || t == QLatin1String("org.kde.plasma.taskmanager");
            });
            if (hasTasks) {
                taskbar = i;
                break;
            }
        }

        for (int i = 0; i < panels.size(); ++i) {
            const QJsonObject p = panels[i].toObject();
            if (i != taskbar) {
                m_extraPanels.append(QVariantMap{{QStringLiteral("id"), p[QStringLiteral("id")].toInt()},
                                                 {QStringLiteral("location"), p[QStringLiteral("location")].toString()}});
                continue;
            }
            m_panel = p[QStringLiteral("id")].toInt();
            m_location = p[QStringLiteral("location")].toString();

            QList<QJsonObject> ws;
            for (const QJsonValue &w : p[QStringLiteral("widgets")].toArray()) {
                ws.append(w.toObject());
            }
            // By position on the panel; any not placed yet (index -1) last.
            std::stable_sort(ws.begin(), ws.end(), [](const QJsonObject &a, const QJsonObject &b) {
                const int ia = a[QStringLiteral("index")].toInt(-1), ib = b[QStringLiteral("index")].toInt(-1);
                return (ia < 0 ? INT_MAX : ia) < (ib < 0 ? INT_MAX : ib);
            });
            for (const QJsonObject &w : std::as_const(ws)) {
                const QString type = w[QStringLiteral("type")].toString();
                const Info i = info(type);
                m_widgets.append(QVariantMap{{QStringLiteral("id"), w[QStringLiteral("id")].toInt()},
                                             {QStringLiteral("type"), type},
                                             {QStringLiteral("name"), i.name},
                                             {QStringLiteral("icon"), i.icon}});
            }
        }
    }

    QSet<QString> present;
    for (const QVariant &w : std::as_const(m_widgets)) {
        present.insert(w.toMap().value(QStringLiteral("type")).toString());
    }
    m_available.clear();
    for (const Offer &o : offers()) {
        if (!m_installed.contains(o.type) || (o.once && present.contains(o.type))) {
            continue;
        }
        const Info i = info(o.type);
        m_available.append(QVariantMap{{QStringLiteral("type"), o.type}, {QStringLiteral("name"), i.name}, {QStringLiteral("icon"), i.icon}});
    }

    Q_EMIT changed();
}

void TaskbarKcm::change(const QString &body)
{
    // Locked again whatever happens: the lock is what keeps edit mode shut.
    evaluate(QStringLiteral(R"(
        setImmutability("mutable");
        try {
            %1
        } finally {
            setImmutability("userImmutable");
        }
    )")
                 .arg(body));
    const QString error = m_error;
    refresh();
    if (!error.isEmpty()) {
        m_error = error;
        Q_EMIT changed();
    }
    // The panel saves its widget order a moment after a change.
    QTimer::singleShot(500, this, [this] {
        if (m_error.isEmpty()) {
            refresh();
        }
    });
}

void TaskbarKcm::setLocation(const QString &location)
{
    if (m_panel < 0 || !locations.contains(location)) {
        return;
    }
    // Another panel on that edge (one added by mistake) moves to the edge
    // the taskbar leaves, so they don't overlap.
    change(QStringLiteral(R"(
        const taskbar = panelById(%1);
        const old = taskbar.location;
        for (const p of panels()) {
            if (p.id !== taskbar.id && p.location === %2) {
                p.location = old;
            }
        }
        taskbar.location = %2;
    )")
               .arg(m_panel)
               .arg(js(location)));
}

void TaskbarKcm::addWidget(const QString &type)
{
    if (m_panel < 0 || !m_installed.contains(type)) {
        return;
    }
    // Before the system tray, where most things go; at the end if there's none.
    change(QStringLiteral(R"(
        const p = panelById(%1);
        const tray = p.widgets("org.kde.plasma.systemtray")[0];
        const at = tray ? tray.index : -1;
        const w = p.addWidget(%2);
        if (w && at >= 0) {
            w.index = at;
        }
    )")
               .arg(m_panel)
               .arg(js(type)));
}

void TaskbarKcm::removeWidget(int id)
{
    if (m_panel < 0) {
        return;
    }
    change(QStringLiteral(R"(
        const w = panelById(%1).widgetById(%2);
        if (w) {
            w.remove();
        }
    )")
               .arg(m_panel)
               .arg(id));
}

void TaskbarKcm::moveWidget(int id, int index)
{
    if (m_panel < 0) {
        return;
    }
    change(QStringLiteral(R"(
        const w = panelById(%1).widgetById(%2);
        if (w) {
            w.index = %3;
        }
    )")
               .arg(m_panel)
               .arg(id)
               .arg(index));
}

void TaskbarKcm::removePanel(int id)
{
    if (id == m_panel) {
        return;
    }
    change(QStringLiteral(R"(
        const p = panelById(%1);
        if (p) {
            p.remove();
        }
    )")
               .arg(id));
}

#include "taskbarkcm.moc"
