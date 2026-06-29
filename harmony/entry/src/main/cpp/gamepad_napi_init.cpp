#include <napi/native_api.h>

#include "game_controller_native.h"
#include "gamepad_napi.h"
#include "usb_ddk_poller.h"
#include "usb_helper.h"

extern "C" {
static napi_value Init(napi_env env, napi_value exports)
{
    GamepadNapi_Init(env, exports);
    GameControllerNapi_Init(env, exports);
    UsbHelper_Init(env, exports);
    UsbDdkPoller_Init(env, exports);
    return exports;
}
}

static napi_module g_gamepadModule = {};

extern "C" __attribute__((constructor)) void RegisterXStreamingGamepadModule(void)
{
    g_gamepadModule.nm_version = 1;
    g_gamepadModule.nm_flags = 0;
    g_gamepadModule.nm_filename = nullptr;
    g_gamepadModule.nm_register_func = Init;
    g_gamepadModule.nm_modname = "xstreaming_gamepad";
    g_gamepadModule.nm_priv = nullptr;
    napi_module_register(&g_gamepadModule);
}
