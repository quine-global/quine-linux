// System Settings' Credits page (README "Credits"): shows
// /usr/share/quine-linux/credits.json, which the image build writes
// (build-credits). Nothing to set, so no buttons.
#pragma once

#include <KQuickConfigModule>
#include <QVariantMap>

class CreditsKcm : public KQuickConfigModule
{
    Q_OBJECT
    // projects, wallpapers, acknowledgements, packages; empty if the file
    // can't be read.
    Q_PROPERTY(QVariantMap credits READ credits CONSTANT)

public:
    CreditsKcm(QObject *parent, const KPluginMetaData &data);

    QVariantMap credits() const { return m_credits; }

private:
    QVariantMap m_credits;
};
