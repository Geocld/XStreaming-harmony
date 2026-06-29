project(rnapp)
cmake_minimum_required(VERSION 3.4.1)
set(CMAKE_SKIP_BUILD_RPATH TRUE)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

get_filename_component(NODE_MODULES "${CMAKE_CURRENT_SOURCE_DIR}/../../../../node_modules" ABSOLUTE)
#set(NODE_MODULES "${CMAKE_CURRENT_SOURCE_DIR}/../../../node_modules")

set(OH_MODULE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../../oh_modules")
set(RNOH_APP_DIR "${CMAKE_CURRENT_SOURCE_DIR}")

set(RNOH_CPP_DIR "${OH_MODULE_DIR}/@rnoh/react-native-openharmony/src/main/cpp")
set(RNOH_GENERATED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/generated")
set(CMAKE_ASM_FLAGS "-Wno-error=unused-command-line-argument -Qunused-arguments")
set(CMAKE_CXX_FLAGS "-fstack-protector-strong -Wl,-z,relro,-z,now,-z,noexecstack -s -fPIE -pie")
add_compile_definitions(WITH_HITRACE_SYSTRACE)
set(WITH_HITRACE_SYSTRACE 1) # for other CMakeLists.txt files to use

add_subdirectory("${RNOH_CPP_DIR}" ./rn)

# 手动链接第三方库 第一步 begin：
add_subdirectory("${OH_MODULE_DIR}/@react-native-oh-tpl/react-native-webview/src/main/cpp" ./webview)
add_subdirectory("${OH_MODULE_DIR}/@react-native-oh-tpl/react-native-gesture-handler/src/main/cpp" ./gesture-handler)
add_subdirectory("${OH_MODULE_DIR}/@react-native-oh-tpl/react-native-safe-area-context/src/main/cpp" ./safe-area)
add_subdirectory("${OH_MODULE_DIR}/@react-native-oh-tpl/react-native-mmkv-storage/src/main/cpp" ./mmkv-storage)
add_subdirectory("${OH_MODULE_DIR}/@react-native-oh-tpl/react-native-svg/src/main/cpp" ./svg)
add_subdirectory("${OH_MODULE_DIR}/@react-native-oh-tpl/cookies/src/main/cpp" ./rn_cookies)
add_subdirectory("${OH_MODULE_DIR}/@react-native-ohos/react-native-restart/src/main/cpp" ./restart)
add_subdirectory("${OH_MODULE_DIR}/@react-native-ohos/react-native-orientation-locker/src/main/cpp" ./orientation-locker)
add_subdirectory("${OH_MODULE_DIR}/@react-native-ohos/react-native-webrtc/src/main/cpp" ./webrtc)
add_subdirectory("${OH_MODULE_DIR}/@react-native-oh-tpl/slider/src/main/cpp" ./slider)
# 手动链接第三方库 第一步 end：

file(GLOB GENERATED_CPP_FILES "./generated/*.cpp")

# 添加rnoh_app共享包
add_library(rnoh_app SHARED
    ${GENERATED_CPP_FILES}
    "./PackageProvider.cpp"
    "${RNOH_CPP_DIR}/RNOHAppNapiBridge.cpp"
)

# 手动链接第三方库 第二步 begin：
target_link_libraries(rnoh_app PUBLIC rnoh)
target_link_libraries(rnoh_app PUBLIC rnoh_webview)
target_link_libraries(rnoh_app PUBLIC rnoh_safe_area)
target_link_libraries(rnoh_app PUBLIC rnoh_gesture_handler)
target_link_libraries(rnoh_app PUBLIC rnoh_mmkv_storage)
target_link_libraries(rnoh_app PUBLIC rnoh_svg)
target_link_libraries(rnoh_app PUBLIC rnoh_restart)
target_link_libraries(rnoh_app PUBLIC rnoh_orientation_locker)
target_link_libraries(rnoh_app PUBLIC rnoh_slider)
target_link_libraries(rnoh_app PUBLIC rnoh_cookies)
target_link_libraries(rnoh_app PUBLIC rnoh_webrtc)
# 手动链接第三方库 第二步 end：

add_library(xstreaming_gamepad SHARED
    "./gamepad_napi_init.cpp"
    "./gamepad_napi.cpp"
    "./game_controller_native.cpp"
    "./usb_helper.cpp"
    "./usb_ddk_poller.cpp"
    "./sdl_gamecontrollerdb.cpp"
)

target_link_libraries(xstreaming_gamepad PUBLIC
    libace_napi.z.so
    libhilog_ndk.z.so
)
