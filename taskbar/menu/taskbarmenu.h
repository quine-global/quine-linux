// The taskbar's right-click menu: Taskbar Settings…, which opens System
// Settings' Taskbar page (kcm_quine_taskbar). It replaces Plasma's standard
// panel menu (org.kde.contextmenu), whose Enter Edit Mode and Add Widgets
// lead to the edit mode we lock away.
#pragma once

#include <Plasma/ContainmentActions>

class QAction;

class TaskbarMenu : public Plasma::ContainmentActions
{
    Q_OBJECT
public:
    TaskbarMenu(QObject *parent, const QVariantList &args);

    QList<QAction *> contextualActions() override;

private:
    void openSettings();

    QAction *m_settings;
};
