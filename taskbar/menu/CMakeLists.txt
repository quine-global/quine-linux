kcoreaddons_add_plugin(org.quine.taskbarmenu
    SOURCES taskbarmenu.cpp taskbarmenu.h
    INSTALL_NAMESPACE "plasma/containmentactions")

target_link_libraries(org.quine.taskbarmenu
    Qt6::Core
    KF6::CoreAddons
    KF6::KIOGui
    KF6::JobWidgets
    Plasma::Plasma)
