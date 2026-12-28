kcmutils_add_qml_kcm(kcm_quine_credits SOURCES creditskcm.cpp creditskcm.h)

target_link_libraries(kcm_quine_credits PRIVATE
    Qt6::Core
    Qt6::Qml
    KF6::CoreAddons
    KF6::KCMUtilsQuick)
