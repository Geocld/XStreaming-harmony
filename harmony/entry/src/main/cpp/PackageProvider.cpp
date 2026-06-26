#include "RNOH/PackageProvider.h"
#include "WebViewPackage.h"
#include "generated/RNOHGeneratedPackage.h"
#include "SafeAreaViewPackage.h"
#include "GestureHandlerPackage.h"
#include "MMKVNativePackage.h"
#include "SVGPackage.h"
#include "RestartPackage.h"
#include "OrientationLockerPackage.h"
#include "SliderPackage.h"
#include "CookiesPackage.h"
#include "WebRTCPackage.h"

using namespace rnoh;

std::vector<std::shared_ptr<Package>> PackageProvider::getPackages(Package::Context ctx) {
    return {
        std::make_shared<RNOHGeneratedPackage>(ctx),
        std::make_shared<WebViewPackage>(ctx),
        std::make_shared<SafeAreaViewPackage>(ctx),
        std::make_shared<GestureHandlerPackage>(ctx),
        std::make_shared<RNOHMMKVStoragePackage>(ctx),
        std::make_shared<RestartPackage>(ctx),
        std::make_shared<OrientationLockerPackage>(ctx),
        std::make_shared<SVGPackage>(ctx),
        std::make_shared<SliderPackage>(ctx),
        std::make_shared<CookiesPackage>(ctx),
        std::make_shared<WebRTCPackage>(ctx)
    };
}