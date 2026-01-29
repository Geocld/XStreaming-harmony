import React from 'react';
import {View} from 'react-native';
import {WebView} from 'react-native-webview';
import Orientation from 'react-native-orientation-locker';
import {
  getSettings,
  saveSettings,
  deleteSetting,
} from '../store/canvasGamepadStore';
import {
  getSettings as getUserSettings,
  saveSettings as saveUserSettings,
} from '../store/settingStore';
import Spinner from '../components/Spinner';

function CustomGamepad({navigation, route}) {
  const [showWebview, setShowWebview] = React.useState(false);
  const webviewRef = React.useRef(null);
  const [title, setTitle] = React.useState('');
  const [userSettings, setUserSettings] = React.useState({});
  const [settings, setSettings] = React.useState({});
  const [injectJs, setInjectJs] = React.useState('');

  React.useEffect(() => {
    let _title = '';
    if (route.params?.name) {
      _title = route.params?.name;
      setTitle(_title);
    }
    const _settings = getSettings();
    let _setting = {};
    if (route.params?.isEdit) {
      if (_settings[_title]) {
        setSettings(_settings[_title]);
        _setting = _settings[_title];
      }
    }

    console.log('xstreamingLog CustomGamepad _setting:', _setting);

    const _userSettings = getUserSettings();
    setUserSettings(_userSettings);

    Orientation.lockToLandscape();

    setInjectJs(`
      window.streamSettings = {canvasSettings: ${JSON.stringify(_setting)}};
    `);

    setTimeout(() => {
      setShowWebview(true);
    }, 2000);

    return () => {
      Orientation.unlockAllOrientations();
    };
  }, [route.params?.name, route.params?.isEdit]);

  const handleWebviewMessage = event => {
    const data = JSON.parse(event.nativeEvent.data);
    const {type, message} = data;
    console.log('xstreamingLog handleWebviewMessage type:', type);
    console.log('xstreamingLog handleWebviewMessage message:', message);
    if (type === 'save') {
      saveSettings(title, message);
      navigation.navigate('Settings');
    }
    if (type === 'delete') {
      if (userSettings.custom_canvas_virtual_gamepad === title) {
        userSettings.custom_canvas_virtual_gamepad = '';
        saveUserSettings(userSettings);
      }
      deleteSetting(title);
      navigation.navigate('Settings');
    }
    if (type === 'exit') {
      navigation.navigate('VirtualGamepadSettings');
    }
  };

  return (
    <View style={{flex: 1}}>
      {showWebview && (
        <WebView
          ref={instance => {
            webviewRef.current = instance;
          }}
          source={{uri: 'resource://rawfile/custom/index.html'}}
          originWhitelist={['*']}
          startInLoadingState={true}
          renderLoading={() => <Spinner loading={true} cancelable={true} />}
          javaScriptEnabled={true}
          cacheEnabled={false}
          setSupportMultipleWindows={false}
          mediaPlaybackRequiresUserAction={false}
          allowsFullscreenVideo={true}
          allowsInlineMediaPlayback={true}
          injectedJavaScript={injectJs}
          onMessage={event => {
            handleWebviewMessage(event);
          }}
          onError={syntheticEvent => {
            const {nativeEvent} = syntheticEvent;
            console.warn('WebView error: ', nativeEvent);
          }}
        />
      )}
    </View>
  );
}

export default CustomGamepad;
