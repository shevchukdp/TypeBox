cmake_minimum_required(VERSION 3.16)

# Single source of truth for the version: the VERSION file.
# CI enforces that git tag vX.Y.Z matches this file before releasing.
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" TYPEBOX_VERSION_RAW)
string(STRIP "${TYPEBOX_VERSION_RAW}" TYPEBOX_VERSION)

project(TypeBox VERSION ${TYPEBOX_VERSION} LANGUAGES CXX C)

# CI word-law gate: the workflow YAML is frozen (agent PAT has no workflow
# scope), so the audit runs at configure time on MSVC GitHub runners.
if(MSVC AND DEFINED ENV{GITHUB_ACTIONS})
    execute_process(
        COMMAND powershell -ExecutionPolicy Bypass -File "${CMAKE_SOURCE_DIR}/tools/audit-words.ps1" -RepoRoot "${CMAKE_SOURCE_DIR}"
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
        RESULT_VARIABLE AUDIT_RESULT
        OUTPUT_VARIABLE AUDIT_OUT
        ERROR_VARIABLE AUDIT_ERR)
    message(STATUS "${AUDIT_OUT}")
    if(NOT AUDIT_RESULT EQUAL 0)
        message(FATAL_ERROR "audit-words failed: ${AUDIT_RESULT}\n${AUDIT_OUT}\n${AUDIT_ERR}")
    endif()
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Static C/C++ runtime for MSVC: the release zip must run without a VC++ redistributable.
if(POLICY CMP0091)
    cmake_policy(SET CMP0091 NEW)
endif()
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

add_executable(TypeBox WIN32 src/main.cpp)

# Version token is stringified in main.cpp via TB_STR(), keep it unquoted here.
target_compile_definitions(TypeBox PRIVATE
    UNICODE _UNICODE
    TYPEBOX_VERSION=${TYPEBOX_VERSION})

target_link_libraries(TypeBox PRIVATE
    user32 shell32 shlwapi gdi32 comctl32 comdlg32 winmm winhttp bcrypt advapi32 ole32 oleaut32 uuid psapi)

# Example plugin (TypeAndRun ABI) — ships in the release zip under Plugins\.
add_library(calc SHARED examples/plugin_calc/calc.c)
target_compile_definitions(calc PRIVATE CALC_BUILDING_DLL)
target_link_libraries(calc PRIVATE user32)
set_target_properties(calc PROPERTIES PREFIX "")

# First three plugins from docs/PLUGIN_GALLERY.md (v0.14.0 wave).
foreach(P units codec vol)
    string(TOUPPER ${P} PU)
    add_library(${P} SHARED examples/plugin_${P}/${P}.c)
    target_compile_definitions(${P} PRIVATE ${PU}_BUILDING_DLL)
    target_link_libraries(${P} PRIVATE user32)
    set_target_properties(${P} PROPERTIES PREFIX "")
endforeach()

# Gallery waves two+three (v0.16.0/v0.17.0): cliphist needs shell32 for its
# optional balloon; winlist (v0.17) is pure user32. taskman (v0.19: restart)
# needs shell32 for ShellExecuteW; pwgen pulls advapi32 for CryptGenRandom.
# timer (v0.21, gallery #7): winmm for the due-alert sound, gdi32 to paint its
# stopwatch mini-window, shell32 for the tray balloon.
# sysmon (v0.22, gallery #8): pure user32 (clipboards) + kernel32 stats calls.
# util (v0.23, RI3 #250/#251): ts + slug, user32 for the clipboard hand-off.
# note (v0.25, user request): quick capture to markdown - shell32 for
# ShellExecuteW/SHCreateDirectoryExW, gdi32 for the editor fonts.
# yt (v0.26, user request): console video search - winhttp for the three-tier
# lookup (Data API / Piped / Invidious), shell32 to open the results.
# weather (v0.28, user request): one-line weather + 2-day forecast - winhttp,
# Open-Meteo (forecast + geocoding) and ipwho.is, ALL keyless, network only
# on an explicitly typed `weather` line (offline-first rule).
# v0.30.0 plugin wave (docs/RESEARCH-PLUGINS-2026-11-18.md top-5):
# nettools: ip/weather/dns/netinfo/ping - winhttp + iphlpapi (adapters, ICMP)
#   + ws2_32 (GetAddrInfoW); typed-lines-only networking, same rule.
# off: shutdown/restart/sleep/hibernate/hybrid/logoff - advapi32 (privileges)
#   + powrprof (SetSuspendState/GetPwrCapabilities); headless = dry-run always.
# todo: persistent list w/ natural-date due - kernel32 file IO only.
# json: fmt/min/get/keys + jwt decode - pure computation, no extra libs.
# v0.31.0: wol (RI3 #238): magic packet over UDP broadcast - ws2_32 only;
#   headless = "would send", never a real packet (power-family contract).
# v0.40.0: cron (ROADMAP-V1 #6/RI3 #248): pure calendar math for cron
#   expressions - no network, no files, no side effects.
# v0.41.0: httpcode (ROADMAP-V1 #6, plugin ladder wave 2): offline 4xx/5xx
#   explainer table - no network, no files, no side effects.
# v0.42.0: cleantemp (ROADMAP-V1 #6, plugin ladder wave 3): temp inventory +
#   guarded wipe - headless dry-run, two-strike confirm.
# v0.43.0: du (ROADMAP-V1 #6, plugin ladder wave 4): offline read-only directory
#   size scan - file/byte totals + top-N entries, capped honestly.
# v0.44.0: port (ROADMAP-V1 #6, plugin ladder wave 5): TCP/UDP owning PID lookup
#   via GetExtendedTcpTable/GetExtendedUdpTable + guarded kill - headless dry-run.
# v0.50.0: color (ROADMAP-V1 Track A): screen color picker - pixel under the
#   cursor as #RRGGBB + RGB, hex preview mode, headless refusal.
foreach(P cliphist taskman winlist pwgen timer sysmon util note yt weather nettools off todo json wol cron httpcode cleantemp du port shot color)
    string(TOUPPER ${P} PU)
    add_library(${P} SHARED examples/plugin_${P}/${P}.c)
    target_compile_definitions(${P} PRIVATE ${PU}_BUILDING_DLL)
    target_link_libraries(${P} PRIVATE user32)
    set_target_properties(${P} PROPERTIES PREFIX "")
endforeach()
target_link_libraries(cliphist PRIVATE shell32 gdi32)
target_link_libraries(taskman  PRIVATE shell32)
target_link_libraries(pwgen    PRIVATE advapi32)
target_link_libraries(timer    PRIVATE shell32 winmm gdi32)
target_link_libraries(util     PRIVATE bcrypt)
target_link_libraries(note     PRIVATE shell32 gdi32)
target_link_libraries(yt       PRIVATE winhttp shell32)
target_link_libraries(weather  PRIVATE winhttp)
target_link_libraries(nettools PRIVATE winhttp iphlpapi ws2_32)
target_link_libraries(off      PRIVATE advapi32 powrprof)
target_link_libraries(wol      PRIVATE ws2_32)
target_link_libraries(port     PRIVATE iphlpapi)
target_link_libraries(shot     PRIVATE gdiplus)
target_link_libraries(color    PRIVATE gdi32)
target_include_directories(cron PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_include_directories(httpcode PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_include_directories(cleantemp PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_include_directories(du PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_include_directories(port PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_include_directories(shot PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_include_directories(color PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
set_property(SOURCE examples/plugin_shot/shot.c PROPERTY LANGUAGE CXX)

# CI wave QA gate: runs the current wave suite twice, regression, and the
# composite screenshot inside the canonical MSVC build run (workflow YAML is
# frozen; the gate lives in the build graph instead). Skipped on local builds.
if(MSVC AND DEFINED ENV{GITHUB_ACTIONS})
    set(TB_ROSTER_NAMES calc units codec vol cliphist taskman winlist pwgen timer sysmon util note yt weather nettools off todo json wol cron httpcode cleantemp du port shot color)
    list(LENGTH TB_ROSTER_NAMES TB_ROSTER_COUNT)
    add_custom_target(wave_qa ALL
        COMMAND powershell -ExecutionPolicy Bypass -File "${CMAKE_SOURCE_DIR}/tools/ci-wave.ps1"
                -RepoRoot "${CMAKE_SOURCE_DIR}"
                -BuildDir "${CMAKE_BINARY_DIR}"
                -ExpectedPlugins ${TB_ROSTER_COUNT}
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
        DEPENDS TypeBox ${TB_ROSTER_NAMES}
        VERBATIM)
endif()

# v0.36 plugin DX: the reference skeleton proves include/typebox_plugin.h
# matches the host ABI. EXCLUDE_FROM_ALL keeps it OUT of `build/*.dll` (the
# release zip roster stays the canonical 19); CI builds the target
# explicitly as the "an agent generated a plugin from a spec" smoke check.
add_library(tbplugin_skeleton SHARED EXCLUDE_FROM_ALL examples/plugin_skeleton/skeleton.c)
target_include_directories(tbplugin_skeleton PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(tbplugin_skeleton PRIVATE user32)
set_target_properties(tbplugin_skeleton PROPERTIES
    PREFIX ""
    OUTPUT_NAME hello                       # -> skeleton/hello.dll on every toolchain
    RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/skeleton
    LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/skeleton)

if(MSVC)
    # /utf-8: source files (i18n.h carries 20 language packs) are UTF-8; without
    # this flag MSVC decodes literals in the system ANSI codepage — the released
    # exe showed Cyrillic as mojibake while ASCII gates stayed green.
    target_compile_options(TypeBox PRIVATE /W4 /utf-8)
    target_compile_options(calc  PRIVATE /utf-8)
else()
    target_compile_options(TypeBox PRIVATE -Wall -Wextra)
    # Static runtime: portable exe, no libgcc/libstdc++ DLLs needed (ConEmu-grade portability).
    target_link_options(TypeBox PRIVATE -municode -static)
endif()
