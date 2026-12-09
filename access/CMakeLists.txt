# Builds System Settings' Accessibility page (kcm_access) on its own, outside
# plasma-desktop's tree: access/build.sh puts plasma-desktop's kcms/access/
# next to this file as access/. The rest of plasma-desktop's top-level
# CMakeLists.txt isn't needed for this one page.
cmake_minimum_required(VERSION 3.16)
project(kcm_access LANGUAGES CXX)
# ECM's helpers otherwise pick their Qt5 variant.
set(QT_MAJOR_VERSION 6)
find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(ECMQtDeclareLoggingCategory)
# kcoreaddons_add_plugin needs it; KDECMakeSettings leaves it unset here.
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)

find_package(Qt6 REQUIRED COMPONENTS Core DBus Gui Qml Quick Widgets)
find_package(Qt6GuiPrivate REQUIRED NO_MODULE)
find_package(KF6 REQUIRED COMPONENTS
  Config CoreAddons GlobalAccel GuiAddons I18n KCMUtils NotifyConfig XmlGui)

add_subdirectory(access)
