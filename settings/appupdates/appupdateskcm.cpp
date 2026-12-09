#include "appupdateskcm.h"

#include <KPluginFactory>
#include <QCollator>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSet>

#include <optional>

#include <algorithm>

K_PLUGIN_CLASS_WITH_JSON(AppUpdatesKcm, "kcm_quine_appupdates.json")

namespace
{
const QString configPath = QStringLiteral("/etc/quine-linux/app-updates.conf");
const QString setter = QStringLiteral("/usr/libexec/quine-linux/app-updates-set");

// configparser's booleans (what quine-app-updates reads the file with).
std::optional<bool> parseBool(const QString &value)
{
    const QString v = value.trimmed().toLower();
    if (v == u"1" || v == u"yes" || v == u"true" || v == u"on") {
        return true;
    }
    if (v == u"0" || v == u"no" || v == u"false" || v == u"off") {
        return false;
    }
    return std::nullopt;
}
}

AppUpdatesKcm::AppUpdatesKcm(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
{
    setButtons(Apply | Default);
}

void AppUpdatesKcm::load()
{
    // The system's file: [Updates] OnLaunch, [Apps] <app ID> = bool. An INI
    // file written by app-updates-set (or by hand, as configparser reads it).
    m_savedUpdateOnLaunch = true;
    m_savedExceptions.clear();
    QFile file(configPath);
    if (file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QString section;
        while (!file.atEnd()) {
            const QString line = QString::fromUtf8(file.readLine()).trimmed();
            if (line.isEmpty() || line.startsWith(u'#') || line.startsWith(u';')) {
                continue;
            }
            if (line.startsWith(u'[') && line.endsWith(u']')) {
                section = line.mid(1, line.size() - 2).trimmed();
                continue;
            }
            const qsizetype eq = line.indexOf(u'=');
            if (eq < 0) {
                continue;
            }
            const QString key = line.left(eq).trimmed();
            const auto value = parseBool(line.mid(eq + 1));
            if (!value) {
                continue;
            }
            if (section == u"Updates" && key == u"OnLaunch") {
                m_savedUpdateOnLaunch = *value;
            } else if (section == u"Apps" && !key.isEmpty()) {
                m_savedExceptions.insert(key, *value);
            }
        }
    }
    m_updateOnLaunch = m_savedUpdateOnLaunch;
    m_exceptions = m_savedExceptions;

    // Installed apps, both installations (an app in both is listed once).
    m_installed.clear();
    QProcess flatpak;
    flatpak.start(QStringLiteral("flatpak"), {QStringLiteral("list"), QStringLiteral("--app"), QStringLiteral("--columns=application,name")});
    if (flatpak.waitForFinished(10000)) {
        QSet<QString> seen;
        const QStringList lines = QString::fromUtf8(flatpak.readAllStandardOutput()).split(u'\n', Qt::SkipEmptyParts);
        for (const QString &line : lines) {
            const QStringList fields = line.split(u'\t');
            const QString id = fields.value(0).trimmed();
            if (id.isEmpty() || seen.contains(id)) {
                continue;
            }
            seen.insert(id);
            const QString name = fields.value(1).trimmed();
            m_installed.append({id, name.isEmpty() ? id : name});
        }
    }

    m_error.clear();
    updateState();
}

QVariantList AppUpdatesKcm::apps() const
{
    QList<App> all = m_installed;
    QSet<QString> listed;
    for (const App &app : all) {
        listed.insert(app.id);
    }
    // Exceptions for apps that aren't installed, so they can be cleared.
    for (auto it = m_exceptions.cbegin(); it != m_exceptions.cend(); ++it) {
        if (!listed.contains(it.key())) {
            all.append({it.key(), it.key()});
        }
    }
    QCollator collator;
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(all.begin(), all.end(), [&](const App &a, const App &b) {
        return collator.compare(a.name, b.name) < 0;
    });

    QVariantList result;
    for (const App &app : all) {
        int mode = Follow;
        if (m_exceptions.contains(app.id)) {
            mode = m_exceptions.value(app.id) ? Always : Never;
        }
        result.append(QVariantMap{
            {QStringLiteral("id"), app.id},
            {QStringLiteral("name"), app.name},
            {QStringLiteral("icon"), app.id}, // Flatpak exports icons by app ID
            {QStringLiteral("mode"), mode},
        });
    }
    return result;
}

void AppUpdatesKcm::setUpdateOnLaunch(bool on)
{
    if (m_updateOnLaunch != on) {
        m_updateOnLaunch = on;
        updateState();
    }
}

void AppUpdatesKcm::setAppMode(const QString &id, int mode)
{
    if (mode == Follow) {
        m_exceptions.remove(id);
    } else {
        m_exceptions.insert(id, mode == Always);
    }
    updateState();
}

void AppUpdatesKcm::defaults()
{
    m_updateOnLaunch = true;
    m_exceptions.clear();
    updateState();
}

void AppUpdatesKcm::updateState()
{
    setNeedsSave(m_updateOnLaunch != m_savedUpdateOnLaunch || m_exceptions != m_savedExceptions);
    setRepresentsDefaults(m_updateOnLaunch && m_exceptions.isEmpty());
    Q_EMIT changed();
}

void AppUpdatesKcm::save()
{
    QJsonObject exceptions;
    for (auto it = m_exceptions.cbegin(); it != m_exceptions.cend(); ++it) {
        exceptions.insert(it.key(), it.value());
    }
    const QByteArray json = QJsonDocument(QJsonObject{
                                              {QStringLiteral("OnLaunch"), m_updateOnLaunch},
                                              {QStringLiteral("Apps"), exceptions},
                                          })
                                .toJson(QJsonDocument::Compact);

    // pkexec asks for an admin's password (com.quineglobal.app-updates.set),
    // in polkit's own dialog: not waited on here, so the page stays drawn.
    auto *process = new QProcess(this);
    m_saving = true;
    m_error.clear();
    Q_EMIT changed();
    connect(process, &QProcess::finished, this, [this, process](int exitCode, QProcess::ExitStatus status) {
        process->deleteLater();
        m_saving = false;
        if (status == QProcess::NormalExit && exitCode == 0) {
            m_savedUpdateOnLaunch = m_updateOnLaunch;
            m_savedExceptions = m_exceptions;
        } else if (exitCode == 126 || exitCode == 127) {
            // pkexec: the password dialog was dismissed, or not authorized.
            m_error = QStringLiteral("The change wasn't applied: it needs an administrator's password.");
        } else {
            const QString detail = QString::fromUtf8(process->readAllStandardError()).trimmed();
            m_error = QStringLiteral("The change wasn't applied%1").arg(detail.isEmpty() ? QStringLiteral(".") : QStringLiteral(": ") + detail);
        }
        updateState();
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            process->deleteLater();
            m_saving = false;
            m_error = QStringLiteral("The change wasn't applied: pkexec couldn't be started.");
            updateState();
        }
    });
    process->start(QStringLiteral("pkexec"), {setter});
    process->write(json);
    process->closeWriteChannel();
}

#include "appupdateskcm.moc"
