# Quine Linux's own System Settings pages (README "Quine Linux settings"),
# for the Containerfile's settings-builder: the "Quine Linux" category
# (categories/) and its pages:
# - appupdates/: App Updates (kcm_quine_appupdates), whether apps update when
#   they're opened, for everyone (quine-app-updates).
# - credits/: Credits (kcm_quine_credits), who made what's in the image.
cmake_minimum_required(VERSION 3.16)
project(quine-settings LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(QT_MAJOR_VERSION 6)
find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})

include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
# kcoreaddons_add_plugin needs it; KDECMakeSettings leaves it unset here.
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)

find_package(Qt6 REQUIRED COMPONENTS Core Qml Quick)
find_package(KF6 REQUIRED COMPONENTS CoreAddons KCMUtils)

install(FILES categories/settings-quine.desktop DESTINATION ${KDE_INSTALL_DATADIR}/systemsettings/categories)
add_subdirectory(appupdates)
add_subdirectory(credits)
