import { RNPackageContext, RNPackage } from '@rnoh/react-native-openharmony/ts';
import { WebViewPackage } from '@react-native-oh-tpl/react-native-webview/ts';
import { GestureHandlerPackage } from '@react-native-oh-tpl/react-native-gesture-handler/ts';
import { SafeAreaViewPackage } from "@react-native-oh-tpl/react-native-safe-area-context/ts";
import { SvgPackage } from '@react-native-oh-tpl/react-native-svg/ts';
import {RNMMKVStoragePackage} from '@react-native-oh-tpl/react-native-mmkv-storage';
import { WebRTCPackage } from '@react-native-ohos/react-native-webrtc';
import { RNRestartPackage } from '@react-native-ohos/react-native-restart/ts';
import { RNOrientationLockerPackage } from '@react-native-ohos/react-native-orientation-locker/ts';
import {CookiesPackage} from '@react-native-oh-tpl/cookies/ts';
import { GeneratedPackage } from './GeneratedPackage';

export function createRNPackages(ctx: RNPackageContext): RNPackage[] {
  return [
    new WebViewPackage(ctx),
    new SafeAreaViewPackage(ctx),
    new GestureHandlerPackage(ctx),
    new RNMMKVStoragePackage(ctx),
    new SvgPackage(ctx),
    new RNRestartPackage(ctx),
    new RNOrientationLockerPackage(ctx),
    new CookiesPackage(ctx),
    new WebRTCPackage(ctx),
    new GeneratedPackage(ctx)
  ];
}