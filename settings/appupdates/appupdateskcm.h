// System Settings' App Updates page (Quine Linux): whether Flatpak apps
// update when they're opened (quine-app-updates, README "App updates on
// launch"), and exceptions for single apps. The setting is the system's,
// for every user: /etc/quine-linux/app-updates.conf. Applying writes it
// through pkexec /usr/libexec/quine-linux/app-updates-set, which asks for
// an admin's password.
#pragma once

#include <KQuickConfigModule>
#include <QHash>
#include <QVariantList>

class AppUpdatesKcm : public KQuickConfigModule
{
    Q_OBJECT
    // Apps update when they're opened, unless an exception says otherwise.
    Q_PROPERTY(bool updateOnLaunch READ updateOnLaunch WRITE setUpdateOnLaunch NOTIFY changed)
    // Installed Flatpak apps, and any others with an exception, by name:
    // {id, name, icon, mode}. mode: 0 follows updateOnLaunch, 1 always
    // updates, 2 never does.
    Q_PROPERTY(QVariantList apps READ apps NOTIFY changed)
    // Why the last Apply didn't happen; empty if it did.
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(bool saving READ saving NOTIFY changed)

public:
    enum Mode { Follow = 0, Always = 1, Never = 2 };
    Q_ENUM(Mode)

    AppUpdatesKcm(QObject *parent, const KPluginMetaData &data);

    bool updateOnLaunch() const { return m_updateOnLaunch; }
    void setUpdateOnLaunch(bool on);
    QVariantList apps() const;
    QString error() const { return m_error; }
    bool saving() const { return m_saving; }

    Q_INVOKABLE void setAppMode(const QString &id, int mode);

    void load() override;
    void save() override;
    void defaults() override;

Q_SIGNALS:
    void changed();

private:
    struct App {
        QString id;
        QString name;
    };

    void updateState();

    bool m_updateOnLaunch = true;
    QHash<QString, bool> m_exceptions; // app ID -> updates on launch
    bool m_savedUpdateOnLaunch = true;
    QHash<QString, bool> m_savedExceptions;
    QList<App> m_installed;
    QString m_error;
    bool m_saving = false;
};
