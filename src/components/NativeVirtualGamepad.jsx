import React from 'react';
import {requireNativeComponent} from 'react-native';
import {getSettings} from '../store/settingStore';

const NativeVirtualGamepadView = requireNativeComponent(
  'NativeVirtualGamepadView',
);

function NativeVirtualGamepad({opacity, joystickMode = 1, style}) {
  const settings = getSettings();
  const opacityValue =
    typeof opacity === 'number' ? opacity : settings.virtual_gamepad_opacity;

  return (
    <NativeVirtualGamepadView
      style={style}
      opacityValue={opacityValue}
      joystickMode={joystickMode}
    />
  );
}

export default NativeVirtualGamepad;
