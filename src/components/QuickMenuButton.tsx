import React from 'react';
import {Pressable, StyleSheet} from 'react-native';
import Svg, {Rect} from 'react-native-svg';

type Props = {
  onPress: () => void;
};

const QuickMenuButton: React.FC<Props> = ({onPress}) => {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel="Quick menu"
      style={({pressed}) => [
        styles.button,
        pressed ? styles.buttonPressed : null,
      ]}
      onPress={onPress}>
      <Svg width={28} height={28} viewBox="0 0 28 28">
        <Rect x={6} y={8} width={16} height={2.6} rx={1.3} fill="#F4F8FF" />
        <Rect x={6} y={13} width={16} height={2.6} rx={1.3} fill="#F4F8FF" />
        <Rect x={6} y={18} width={16} height={2.6} rx={1.3} fill="#F4F8FF" />
      </Svg>
    </Pressable>
  );
};

const styles = StyleSheet.create({
  button: {
    width: 48,
    height: 48,
    alignItems: 'center',
    justifyContent: 'center',
  },
  buttonPressed: {
    opacity: 0.55,
  },
});

export default QuickMenuButton;
