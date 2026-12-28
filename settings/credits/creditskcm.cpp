#include "creditskcm.h"

#include <KPluginFactory>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>

K_PLUGIN_CLASS_WITH_JSON(CreditsKcm, "kcm_quine_credits.json")

CreditsKcm::CreditsKcm(QObject *parent, const KPluginMetaData &data)
    : KQuickConfigModule(parent, data)
{
    setButtons(NoAdditionalButton);
    QFile file(QStringLiteral("/usr/share/quine-linux/credits.json"));
    if (file.open(QIODevice::ReadOnly)) {
        m_credits = QJsonDocument::fromJson(file.readAll()).object().toVariantMap();
    }
}

#include "creditskcm.moc"
