import React from 'react';
import {
  StyleSheet,
  View,
  Alert,
  ScrollView,
  NativeModules,
  NativeEventEmitter,
  DeviceEventEmitter,
  Vibration,
} from 'react-native';
import {useSelector} from 'react-redux';
import {getSettings, saveSettings} from '../store/settingStore';
import SettingItem from '../components/SettingItem';

import {RTNXal} from 'rtn-xal';

function DebugScreen({navigation, route}) {
  React.useEffect(() => {
    console.log('xstreamingLog RTNXal:', RTNXal);
    const _settings = getSettings();

    console.log('_settings:', _settings);

    const eventEmitter = new NativeEventEmitter();

    // eventEmitter.addListener('onDeviceConnect', event => {
    //   Alert.alert('onDeviceConnect', JSON.stringify(event));
    // });

    // e.g.
    // { params: '[["buttonFlags","0"],["leftTrigger","0"],["rightTrigger","0"],["leftStickX","-749"],["leftStickY","-1349"],["rightStickX","-1124"],["rightStickY","601"]]' }
    DeviceEventEmitter.addListener('BleGamepadReport', e => {
      console.log('xstreamingLog BleControllerManager event:', e);
    });

    // e.g.
    DeviceEventEmitter.addListener('HidGamepadReport', e => {
      console.log('xstreamingLog HidGamepadReport event:', e);
    });

    navigation.addListener('beforeRemove', e => {
      console.log('beforeRemove:', e.data.action.type);
      // e.preventDefault();
    });
  }, [navigation]);

  return (
    <ScrollView>
      <SettingItem
        title={'Vibration(Native)'}
        description={'Test gamepad vibration'}
        onPress={async () => {
          const value = await RTNXal?.add(3, 7);
          console.log('xstreamingLog RTNXal add value:', value);

          RTNXal?.initBle();
        }}
      />

      <SettingItem
        title={'Trigger Rumble(xbox one controller)'}
        description={'Test gamepad trigger rumble with override mode'}
        onPress={() => {}}
      />

      <SettingItem
        title={'Device rumble'}
        description={'Test rumble'}
        onPress={() => {
          Vibration.vibrate(1000);
        }}
      />

      <SettingItem
        title={'USB device read'}
        description={'USB device read'}
        onPress={() => {
          RTNXal?.startUsb();
        }}
      />

      <SettingItem
        title={'USB rumble'}
        description={'USB rumble'}
        onPress={() => {
          RTNXal?.sendCommand(32767, 32767, 30000, 30000);

          setTimeout(() => {
            RTNXal?.sendCommand(0, 0, 0, 0);
          }, 300);
        }}
      />
    </ScrollView>
  );
}

export default DebugScreen;
