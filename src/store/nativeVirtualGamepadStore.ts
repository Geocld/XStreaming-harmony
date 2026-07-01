import {storage} from './mmkv';

const STORE_KEY = 'native.virtual.gamepad.layout';

export const getNativeVirtualGamepadLayout = (): string => {
  return storage.getString(STORE_KEY) || '';
};

export const saveNativeVirtualGamepadLayout = (layoutJson: string) => {
  if (layoutJson) {
    storage.setString(STORE_KEY, layoutJson);
  }
};

export const clearNativeVirtualGamepadLayout = () => {
  storage.removeItem(STORE_KEY);
};
