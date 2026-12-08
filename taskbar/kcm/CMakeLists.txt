kcmutils_add_qml_kcm(kcm_quine_taskbar SOURCES taskbarkcm.cpp taskbarkcm.h)

target_link_libraries(kcm_quine_taskbar PRIVATE
    Qt6::Core
    Qt6::DBus
    Qt6::Qml
    KF6::CoreAddons
    KF6::KCMUtilsQuick
    Plasma::Plasma)
