kcmutils_add_qml_kcm(kcm_quine_appupdates SOURCES appupdateskcm.cpp appupdateskcm.h)

target_link_libraries(kcm_quine_appupdates PRIVATE
    Qt6::Core
    Qt6::Qml
    KF6::CoreAddons
    KF6::KCMUtilsQuick)
