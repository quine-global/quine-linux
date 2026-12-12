kcoreaddons_add_plugin(com.quineglobal.taskbarmenu
    SOURCES taskbarmenu.cpp taskbarmenu.h
    INSTALL_NAMESPACE "plasma/containmentactions")

target_link_libraries(com.quineglobal.taskbarmenu
    Qt6::Core
    KF6::CoreAddons
    KF6::KIOGui
    KF6::JobWidgets
    Plasma::Plasma)
