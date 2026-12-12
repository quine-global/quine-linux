#include "taskbarmenu.h"

#include <KIO/CommandLauncherJob>
#include <KNotificationJobUiDelegate>
#include <KPluginFactory>
#include <Plasma/Containment>
#include <QAction>
#include <QIcon>

TaskbarMenu::TaskbarMenu(QObject *parent, const QVariantList &args)
    : Plasma::ContainmentActions(parent, args)
    , m_settings(new QAction(QIcon::fromTheme(QStringLiteral("configure")), QStringLiteral("Taskbar Settings…"), this))
{
    connect(m_settings, &QAction::triggered, this, &TaskbarMenu::openSettings);
}

QList<QAction *> TaskbarMenu::contextualActions()
{
    QList<QAction *> actions;
    // The panel's own actions, if it has any, as the standard menu shows them.
    if (Plasma::Containment *c = containment()) {
        actions << c->contextualActions();
    }
    actions << m_settings;
    return actions;
}

void TaskbarMenu::openSettings()
{
    auto job = new KIO::CommandLauncherJob(QStringLiteral("systemsettings"), {QStringLiteral("kcm_quine_taskbar")});
    job->setDesktopName(QStringLiteral("systemsettings"));
    job->setUiDelegate(new KNotificationJobUiDelegate(KJobUiDelegate::AutoErrorHandlingEnabled));
    job->start();
}

K_PLUGIN_CLASS_WITH_JSON(TaskbarMenu, "com.quineglobal.taskbarmenu.json")

#include "taskbarmenu.moc"
