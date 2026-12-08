// System Settings' Taskbar page: where the taskbar sits and which widgets
// it holds, in place of Plasma's edit mode, which the shell's lock keeps
// shut (overlay/.../updates/92-quine-taskbar-locked.js).
//
// It changes the shell through plasmashell's scripting interface on D-Bus
// (org.kde.PlasmaShell.evaluateScript), unlocking it for the length of one
// script and locking it again at the end.
#pragma once

#include <KQuickConfigModule>
#include <QHash>
#include <QVariantList>

class TaskbarKcm : public KQuickConfigModule
{
    Q_OBJECT
    // "top", "bottom", "left" or "right"; empty if there's no taskbar.
    Q_PROPERTY(QString location READ location NOTIFY changed)
    // The taskbar's widgets in order: {id, type, name, icon}.
    Q_PROPERTY(QVariantList widgets READ widgets NOTIFY changed)
    // What can be added: {type, name, icon}.
    Q_PROPERTY(QVariantList available READ available NOTIFY changed)
    // Panels besides the taskbar: {id, location}.
    Q_PROPERTY(QVariantList extraPanels READ extraPanels NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)

public:
    TaskbarKcm(QObject *parent, const KPluginMetaData &data);

    QString location() const { return m_location; }
    QVariantList widgets() const { return m_widgets; }
    QVariantList available() const { return m_available; }
    QVariantList extraPanels() const { return m_extraPanels; }
    QString error() const { return m_error; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void setLocation(const QString &location);
    Q_INVOKABLE void addWidget(const QString &type);
    Q_INVOKABLE void removeWidget(int id);
    Q_INVOKABLE void moveWidget(int id, int index);
    Q_INVOKABLE void removePanel(int id);

Q_SIGNALS:
    void changed();

private:
    struct Info {
        QString name;
        QString icon;
    };

    // Runs a script in plasmashell; its print() output, or a null string
    // (and m_error set) if it failed.
    QString evaluate(const QString &script);
    // Runs `body` with the shell unlocked, then refreshes.
    void change(const QString &body);
    Info info(const QString &type) const;

    int m_panel = -1;
    QString m_location;
    QVariantList m_widgets;
    QVariantList m_available;
    QVariantList m_extraPanels;
    QString m_error;
    QHash<QString, Info> m_installed;
};
