import React from 'react';
import {requireNativeComponent} from 'react-native';

const NativeVirtualGamepadView = requireNativeComponent(
  'NativeVirtualGamepadView',
);

function NativeVirtualGamepad({opacity = 0.7, joystickMode = 1, style}) {
  return (
    <NativeVirtualGamepadView
      style={style}
      opacityValue={opacity}
      joystickMode={joystickMode}
    />
  );
}

export default NativeVirtualGamepad;
