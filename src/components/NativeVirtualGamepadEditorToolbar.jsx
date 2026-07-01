import React from 'react';
import {StyleSheet, View} from 'react-native';
import {Button} from 'react-native-paper';
import {useTranslation} from 'react-i18next';

function NativeVirtualGamepadEditorToolbar({onDone, onReset}) {
  const {t} = useTranslation();

  return (
    <View style={styles.toolbar} pointerEvents="box-none">
      <Button mode="outlined" compact onPress={onReset}>
        {t('Reset')}
      </Button>
      <Button
        mode="contained"
        compact
        style={styles.doneButton}
        onPress={onDone}>
        {t('Done')}
      </Button>
    </View>
  );
}

const styles = StyleSheet.create({
  toolbar: {
    position: 'absolute',
    top: 16,
    right: 16,
    zIndex: 20,
    flexDirection: 'row',
  },
  doneButton: {
    marginLeft: 8,
  },
});

export default NativeVirtualGamepadEditorToolbar;
