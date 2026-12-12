# Our taskbar controls, which stand in for Plasma's edit mode (README,
# "The taskbar"), for the Containerfile's taskbar-builder:
# - kcm/: System Settings' Taskbar page (kcm_quine_taskbar): where the
#   taskbar sits and which widgets it holds. It changes the shell through
#   plasmashell's scripting interface on D-Bus, unlocking it only while it
#   makes the change.
# - menu/: the panel's right-click menu (com.quineglobal.taskbarmenu, a
#   containment actions plugin), which opens that page.
cmake_minimum_required(VERSION 3.16)
project(quine-taskbar LANGUAGES CXX)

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

find_package(Qt6 REQUIRED COMPONENTS Core DBus Gui Qml Quick)
find_package(KF6 REQUIRED COMPONENTS CoreAddons JobWidgets KCMUtils KIO)
find_package(Plasma REQUIRED)

add_subdirectory(kcm)
add_subdirectory(menu)
