import React from 'react';
import {
  View,
  Alert,
  Vibration,
  StyleSheet,
  ScrollView,
  Dimensions,
  ToastAndroid,
  DeviceEventEmitter,
} from 'react-native';
import {
  Portal,
  Modal,
  Card,
  List,
  Button,
  IconButton,
  TextInput,
  Text,
} from 'react-native-paper';
import {WebView} from 'react-native-webview';
import Orientation from 'react-native-orientation-locker';
import XcloudApi from '../xCloud';
import {useSelector} from 'react-redux';
import {getSettings, saveSettings} from '../store/settingStore';
import {getSettings as getCanvasSettings} from '../store/canvasGamepadStore';
import {useTranslation} from 'react-i18next';
import {debugFactory} from '../utils/debug';
import WebApi from '../web';
import Spinner from '../components/Spinner';
// import Display from '../components/Display';
// import FSRDisplay from '../components/FSRDisplay';

import {BUTTON_FLAGS} from '../common/buttonFlags';

import {RTNXal} from 'rtn-xal';

const log = debugFactory('StreamScreen');

const CONNECTED = 'connected';

const gpState = {
  A: 0,
  B: 0,
  X: 0,
  Y: 0,
  LeftShoulder: 0,
  RightShoulder: 0,
  LeftTrigger: 0,
  RightTrigger: 0,
  View: 0,
  Menu: 0,
  LeftThumb: 0,
  RightThumb: 0,
  DPadUp: 0,
  DPadDown: 0,
  DPadLeft: 0,
  DPadRight: 0,
  Nexus: 0,

  LeftThumbXAxis: 0.0,
  LeftThumbYAxis: 0.0,
  RightThumbXAxis: 0.0,
  RightThumbYAxis: 0.0,
};

const getPressedButtons = combinedValue => {
  const pressedButtons = [];
  for (const [button, value] of Object.entries(BUTTON_FLAGS)) {
    // eslint-disable-next-line no-bitwise
    if ((combinedValue & value) === value) {
      pressedButtons.push(button);
    }
  }
  return pressedButtons;
};

function StreamScreen({navigation, route}) {
  const {t} = useTranslation();
  const authentication = useSelector(state => state.authentication);
  const streamingTokens = useSelector(state => state.streamingTokens);
  const webToken = useSelector(state => state.webToken);

  const [xHomeApi, setXHomeApi] = React.useState(null);
  const [xCloudApi, setXCloudApi] = React.useState(null);
  const [settings, setSettings] = React.useState({});
  const [canvasSettings, setCanvasSettings] = React.useState({});
  const [isExiting, setIsExiting] = React.useState(false);
  const [showModal, setShowModal] = React.useState(false);
  const [showTipsModal, setShowTipsModal] = React.useState(false);
  const [showWebview, setShowWebview] = React.useState(false);
  const [injectJs, setInjectJs] = React.useState('');
  const [showDisplayModal, setShowDisplayModal] = React.useState(false);
  const [showFSRDisplayModal, setShowFSRDisplayModal] = React.useState(false);
  const [showMessageModal, setShowMessageModal] = React.useState(false);
  const [showVirtualGamepad, setShowVirtualGamepad] = React.useState(false);
  const [connectState, setConnectState] = React.useState('');
  const [performance, setPerformance] = React.useState({});
  const [showPerformance, setShowPerformance] = React.useState(false);
  const [needPoweroff, setNeedPoweroff] = React.useState(false);
  const [modalMaxHeight, setModalMaxHeight] = React.useState(250);
  const [message, setMessage] = React.useState('');
  const [messageSending, setMessageSending] = React.useState(false);
  const [openMicro, setOpenMicro] = React.useState(false);
  const [isMock, setIsMock] = React.useState(false);

  const timer = React.useRef(undefined);
  const isRightstickMoving = React.useRef(false);
  const isConnectedShow = React.useRef(false);
  const hidGamepadEventListener = React.useRef(null);
  const bleGamepadEventListener = React.useRef(null);
  const usbGamepadEventListener = React.useRef(null);
  const focusTimer = React.useRef(undefined);

  React.useEffect(() => {
    const _settings = getSettings();
    setSettings(_settings);
    console.log('xstreamingLog Get localSettings:', _settings);

    if (_settings.bind_usb_device) {
      RTNXal?.startUsb();
    }

    // Canvas controllers
    const _canvasControllerSettings = getCanvasSettings();
    let _canvasSettings = {};
    if (_settings.custom_canvas_virtual_gamepad !== '') {
      const canvasConfigs =
        _canvasControllerSettings[_settings.custom_canvas_virtual_gamepad];
      if (canvasConfigs) {
        setCanvasSettings(canvasConfigs);
        _canvasSettings = canvasConfigs;
      }
    }

    if (route.params?.sessionId) {
      log.info('Stream screen receive sessionId:', route.params?.sessionId);
    }
    if (route.params?.streamType) {
      log.info('Stream screen receive streamType:', route.params?.streamType);
    }
    if (route.params?.isMock) {
      log.info('Stream screen receive isMock:', route.params?.isMock);
    }
    setIsMock(!!route.params?.isMock);

    if (!route.params?.isMock) {
      if (streamingTokens.xHomeToken) {
        const _xHomeApi = new XcloudApi(
          streamingTokens.xHomeToken.getDefaultRegion().baseUri,
          streamingTokens.xHomeToken.data.gsToken,
          'home',
          authentication,
        );
        setXHomeApi(_xHomeApi);
      }
      if (streamingTokens.xCloudToken) {
        const _xCloudApi = new XcloudApi(
          streamingTokens.xCloudToken.getDefaultRegion().baseUri,
          streamingTokens.xCloudToken.data.gsToken,
          'cloud',
          authentication,
        );
        setXCloudApi(_xCloudApi);
      }
    }

    const handleGamepadEvent = params => {
      if (!params) {
        return;
      }
      const {
        buttonFlags,
        leftTrigger,
        rightTrigger,
        leftStickX,
        leftStickY,
        rightStickX,
        rightStickY,
      } = params;
      // Button
      if (buttonFlags !== 0) {
        const keys = getPressedButtons(buttonFlags);
        setGpState(keys);
      } else {
        resetButtonState();
      }

      // Trigger
      gpState.LeftTrigger = leftTrigger;
      gpState.RightTrigger = rightTrigger;

      // Joystick
      gpState.LeftThumbXAxis = normaliseAxis(leftStickX);
      gpState.LeftThumbYAxis = normaliseAxis(leftStickY);
      gpState.RightThumbXAxis = normaliseAxis(rightStickX);
      gpState.RightThumbYAxis = normaliseAxis(rightStickY);
    };

    // bleGamepadEventListener.current = DeviceEventEmitter.addListener(
    //   'BleGamepadReport',
    //   e => {
    //     console.log('xstreamingLog BleGamepadReport event:', e);
    //     let params = e.params;
    //     params = JSON.parse(params);

    //     let _params = {};
    //     params.forEach(param => {
    //       _params[param[0]] = param[1];
    //     });

    //     const {
    //       buttonFlags,
    //       leftTrigger,
    //       rightTrigger,
    //       leftStickX,
    //       leftStickY,
    //       rightStickX,
    //       rightStickY,
    //     } = _params;
    //     // Button
    //     if (buttonFlags !== 0) {
    //       const keys = getPressedButtons(buttonFlags);
    //       setGpState(keys);
    //     } else {
    //       resetButtonState();
    //     }

    //     // Trigger
    //     gpState.LeftTrigger = leftTrigger;
    //     gpState.RightTrigger = rightTrigger;

    //     // Joystick
    //     gpState.LeftThumbXAxis = normaliseAxis(leftStickX);
    //     gpState.LeftThumbYAxis = normaliseAxis(leftStickY);
    //     gpState.RightThumbXAxis = normaliseAxis(rightStickX);
    //     gpState.RightThumbYAxis = normaliseAxis(rightStickY);
    //   },
    // );

    hidGamepadEventListener.current = DeviceEventEmitter.addListener(
      'HidGamepadReport',
      e => {
        console.log('xstreamingLog HidGamepadReport event:', e);
        handleGamepadEvent(e.params);
      },
    );

    usbGamepadEventListener.current = DeviceEventEmitter.addListener(
      'UsbGamepadReport',
      e => {
        if (_settings.bind_usb_device) {
          console.log('xstreamingLog UsbGamepadReport event:', e);
          handleGamepadEvent(e.params);
        }
      },
    );

    const resetButtonState = () => {
      const keys = [
        'A',
        'B',
        'X',
        'Y',
        'LeftShoulder',
        'RightShoulder',
        'View',
        'Menu',
        'LeftThumb',
        'RightThumb',
        'DPadUp',
        'DPadDown',
        'DPadLeft',
        'DPadRight',
        'Nexus',
      ];
      keys.forEach(k => {
        gpState[k] = 0;
      });
    };

    const setGpState = combinedKeys => {
      const keys = [
        'A',
        'B',
        'X',
        'Y',
        'LeftShoulder',
        'RightShoulder',
        'View',
        'Menu',
        'LeftThumb',
        'RightThumb',
        'DPadUp',
        'DPadDown',
        'DPadLeft',
        'DPadRight',
        'Nexus',
      ];
      keys.forEach(k => {
        if (combinedKeys.includes(k)) {
          gpState[k] = 1;
        } else {
          gpState[k] = 0;
        }
      });
    };

    const normaliseAxis = value => {
      if (_settings.dead_zone) {
        if (Math.abs(value) < _settings.dead_zone) {
          return 0;
        }

        value = value - Math.sign(value) * _settings.dead_zone;
        value /= 1.0 - _settings.dead_zone;

        // Joystick edge compensation
        const THRESHOLD = 0.8;
        const MAX_VALUE = 1;
        const compensation = _settings.edge_compensation / 100 || 0;
        if (Math.abs(value) > THRESHOLD) {
          if (value > 0) {
            value = Math.min(value + compensation, MAX_VALUE);
          } else {
            value = Math.max(value - compensation, -MAX_VALUE);
          }
        }
        return value;
      } else {
        return value;
      }
    };

    navigation.addListener('beforeRemove', e => {
      if (e.data.action.type !== 'GO_BACK') {
        navigation.dispatch(e.data.action);
      } else {
        e.preventDefault();

        // Show confirm modal
        setShowModal(true);
        Vibration.cancel();
        RTNXal?.sendCommand(0, 0, 0, 0);
      }
    });

    setTimeout(() => {
      Orientation.lockToLandscape();

      setInjectJs(`
        window.streamSettings = {json: ${JSON.stringify({
          settings: _settings,
          canvasSettings: _canvasSettings,
          streamType: route.params?.streamType,
        })}};
      `);

      setTimeout(() => {
        const {height: dHeight} = Dimensions.get('window');
        setModalMaxHeight(dHeight - 50);
        setShowWebview(true);
        setTimeout(() => {
          webviewRef.current && webviewRef.current.requestFocus();
        }, 100);
      }, 800);
    }, 500);

    // 没有使用USB驱动，需要保持焦点保证原生驱动正常工作
    if (!_settings.bind_usb_device) {
      focusTimer.current = setInterval(() => {
        RTNXal?.focus();
      }, 16);
    }

    timer.current = setInterval(() => {
      postData2Webview('gamepad', gpState);
    }, 1000 / _settings.polling_rate);

    return () => {
      Orientation.unlockAllOrientations();
      timer.current && clearInterval(timer.current);
      focusTimer.current && clearInterval(focusTimer.current);
      // bleGamepadEventListener.current &&
      //   bleGamepadEventListener.current.remove();
      hidGamepadEventListener.current &&
        hidGamepadEventListener.current.remove();
      usbGamepadEventListener.current &&
        usbGamepadEventListener.current.remove();
      Vibration.cancel();
      RTNXal?.sendCommand(0, 0, 0, 0);
      _settings.bind_usb_device && RTNXal?.stopUsb();
    };
  }, [
    route.params?.sessionId,
    route.params?.streamType,
    route.params?.isMock,
    streamingTokens,
    navigation,
    authentication,
  ]);

  const streamApi = route.params?.streamType === 'cloud' ? xCloudApi : xHomeApi;

  const webviewRef = React.useRef(null);

  const handlePowerOff = async () => {
    if (!isMock) {
      const webApi = new WebApi(webToken);
      const powerOffRes = await webApi.powerOff(route.params?.sessionId);
      console.log('powerOff:', powerOffRes);
    }
  };

  const handleSendMessage = async () => {
    if (!isMock) {
      const webApi = new WebApi(webToken);
      setMessageSending(true);
      let text = message.trim();
      if (message > 100) {
        text = text.substring(0, 100);
      }
      try {
        await webApi.sendText(route.params?.sessionId, text);
        setMessage('');
        ToastAndroid.show(t('Sended'), ToastAndroid.SHORT);
      } catch (e) {}
      setMessageSending(false);
    }
  };

  const handleExit = () => {
    if (isExiting) {
      return;
    }
    postData2Webview('hidePerformance', {});
    setIsExiting(true);
    if (isMock) {
      Orientation.unlockAllOrientations();
      navigation.navigate({
        name: 'Home',
        params: {needRefresh: false},
      });
    } else {
      streamApi.stopStream().then(() => {
        if (needPoweroff) {
          handlePowerOff();
        }
        setTimeout(() => {
          setIsExiting(false);
          Orientation.unlockAllOrientations();
          if (route.params?.streamType === 'cloud') {
            navigation.navigate('Cloud');
          } else {
            navigation.navigate({
              name: 'Home',
              params: {needRefresh: true},
            });
          }
        }, 500);
      });
    }
  };

  const handleTimeoutExit = () => {
    streamApi.stopStream().then(() => {
      authentication._tokenStore &&
        authentication._tokenStore.clearTokenUpdateTime();
      setTimeout(() => {
        navigation.navigate({
          name: 'Home',
          params: {needRefresh: true},
        });
      }, 100);
    });
  };

  const handleCloseModal = () => {
    setShowModal(false);
    if (settings.gamepad_kernal === 'Web') {
      webviewRef.current && webviewRef.current.requestFocus();
    }
  };

  const postData2Webview = (type, value) => {
    webviewRef.current &&
      webviewRef.current.postMessage(JSON.stringify({type, value}));
  };

  const handleWebviewMessage = event => {
    const data = JSON.parse(event.nativeEvent.data);
    const {type, message: webviewMsg} = data;
    // console.log('handleWebviewMessage type:', type);
    // console.log('handleWebviewMessage message:', message);
    if (type === 'other') {
      Alert.alert(webviewMsg);
    }
    if (type === 'xcloudReady') {
      if (isMock) {
        setTimeout(() => {
          postData2Webview('startSessionEnd', {});
        }, 1500);
      } else {
        const _settings = getSettings();
        log.info('Get localSettings:', _settings);

        streamApi
          .startSession(route.params?.sessionId, _settings.resolution)
          .then(configuration => {
            console.log('*****startSessionEnd:', configuration);
            postData2Webview('startSessionEnd', configuration);
          })
          .catch(e => {
            if (e !== '') {
              let msg = '';
              if (typeof e === 'string') {
                if (e.includes('WaitingForServerToRegister')) {
                  msg =
                    '[StartSession] Fail:' +
                    t('WaitingForServerToRegister') +
                    e;
                } else if (e.includes('xboxstreaminghelper.cpp')) {
                  msg =
                    '[StartSession] Fail:' + t('XboxstreaminghelperErr') + e;
                } else {
                  msg = '[StartSession] Fail:' + e;
                }
                msg = t('WaitStateError') + '\n' + msg;
              } else {
                if (e.message?.indexOf('400') > -1) {
                  const error = t('noAllow');
                  msg =
                    `[StartSession](${route.params?.streamType}) Fail:` + error;
                } else {
                  msg = `[StartSession](${route.params?.streamType}) Fail:` + e;
                }
              }
              Alert.alert(t('Warning'), msg, [
                {
                  text: t('Confirm'),
                  style: 'default',
                  onPress: () => {
                    if (isExiting) {
                      return;
                    }
                    navigation.navigate('Home');
                  },
                },
              ]);
            }
          });
      }
    }
    if (type === 'xcloudOfferReady') {
      console.log('xstreamingLog receive client offer:', webviewMsg);
      // sendSdp
      streamApi
        .sendSDPOffer(webviewMsg)
        .then(sdpResponse => {
          console.log(
            'xstreamingLog sdpResponse.exchangeResponse:',
            sdpResponse,
          );
          if (sdpResponse) {
            const sdpDetails = JSON.parse(sdpResponse.exchangeResponse);
            postData2Webview('sendSDPOfferEnd', sdpDetails);
          } else {
            Alert.alert(
              t('Warning'),
              '[sendSDPOffer] 失败: SDP服务器返回为空，请退出重试',
              [
                {
                  text: t('Confirm'),
                  style: 'default',
                  onPress: () => {
                    handleExit();
                  },
                },
              ],
            );
          }
        })
        .catch(e => {
          Alert.alert(t('Warning'), '[sendSDPOffer] fail:' + e, [
            {
              text: t('Confirm'),
              style: 'default',
              onPress: () => {
                handleExit();
              },
            },
          ]);
        });
    }
    if (type === 'sendICEReady') {
      log.info('sendICEReady');
      if (isMock) {
        postData2Webview('sendIceEnd', []);
      } else {
        // SendICE
        streamApi
          .sendICECandidates(webviewMsg)
          .then(candidates => {
            log.info('Client - ICE Candidates:', JSON.stringify(candidates));
            postData2Webview('sendIceEnd', candidates);
          })
          .catch(e => {
            Alert.alert(t('Warning'), '[sendICECandidates] fail:' + e, [
              {
                text: t('Confirm'),
                style: 'default',
                onPress: () => {
                  handleExit();
                },
              },
            ]);
          });
      }
    }
    if (type === 'sendKeepalive') {
      log.info('sendKeepalive');
      if (isMock) {
        return;
      }
      streamApi
        .sendKeepalive()
        .then(result => {
          log.info('StartStream keepalive:', JSON.stringify(result));
        })
        .catch(error => {
          log.error(
            'Failed to send keepalive. Error details:\n',
            JSON.stringify(error),
          );
        });
    }
    if (type === 'streamingClosed') {
      Alert.alert(t('Warning'), 'Streaming is closed.', [
        {
          text: t('Confirm'),
          style: 'default',
          onPress: () => {
            handleExit();
          },
        },
      ]);
    }
    if (type === 'rumble') {
      const {rumbleData} = webviewMsg;
      if (!settings.vibration) {
        return;
      }

      if (settings.vibration_mode === 'Device') {
        if (
          rumbleData.strongMagnitude === 0 ||
          rumbleData.weakMagnitude === 0
        ) {
          Vibration.cancel();
        } else {
          Vibration.vibrate(rumbleData.duration / 10);
        }
      } else {
        let weakMagnitude = rumbleData.weakMagnitude * 32767;
        let strongMagnitude = rumbleData.strongMagnitude * 32767;
        let leftTrigger = rumbleData.leftTrigger * 32767;
        let rightTrigger = rumbleData.rightTrigger * 32767;

        weakMagnitude = weakMagnitude * 100 * settings.rumble_intensity;
        strongMagnitude = strongMagnitude * 100 * settings.rumble_intensity;

        if (weakMagnitude > 32767) {
          weakMagnitude = 32767;
        }
        if (strongMagnitude > 32767) {
          strongMagnitude = 32767;
        }
        if (leftTrigger > 32767) {
          leftTrigger = 32767;
        }
        if (rightTrigger > 32767) {
          rightTrigger = 32767;
        }

        if (weakMagnitude > 0 || strongMagnitude > 0) {
          if (leftTrigger > 0 || rightTrigger > 0) {
            leftTrigger = leftTrigger;
            rightTrigger = rightTrigger;
          } else {
            leftTrigger = 0;
            rightTrigger = 0;
          }
        } else {
          leftTrigger = 0;
          rightTrigger = 0;
        }

        console.log('xstreamingLog rumble data:', {
          weakMagnitude,
          strongMagnitude,
          leftTrigger,
          rightTrigger,
        });

        RTNXal?.sendCommand(
          strongMagnitude,
          weakMagnitude,
          leftTrigger,
          rightTrigger,
        );

        if (strongMagnitude === 0 && weakMagnitude === 0) {
          setTimeout(() => {
            RTNXal?.sendCommand(0, 0, 0, 0);
          }, 32);
        }

        if (rumbleData.duration <= 20) {
          setTimeout(() => {
            RTNXal?.sendCommand(0, 0, 0, 0);
          }, 300);
        }
      }
    }
    if (type === 'performance') {
      const oldPerf = performance;
      const perf = webviewMsg;

      if (oldPerf) {
        if (
          (!perf.br || perf.br === '--') &&
          oldPerf.br &&
          oldPerf.br !== '--'
        ) {
          perf.br = oldPerf.br;
        }
        if (
          (!perf.decode || perf.decode === '--') &&
          oldPerf.decode &&
          oldPerf.decode !== '--'
        ) {
          perf.decode = oldPerf.decode;
        }
      }
      setPerformance(perf);
    }
    if (type === 'connectionstate') {
      // Toggle microphone
      if (
        connectState === CONNECTED &&
        (webviewMsg === 'new' || webviewMsg === 'connecting')
      ) {
        return;
      }
      setConnectState(webviewMsg);
      if (webviewMsg === CONNECTED) {
        if (!isConnectedShow.current) {
          setShowTipsModal(true);
          isConnectedShow.current = true;
        }
      }
      // Alway show virtual gamepad
      if (webviewMsg === CONNECTED && settings.show_virtual_gamead) {
        setShowVirtualGamepad(true);
        postData2Webview('showGamepad', {});
      }

      // Alway show performance
      if (webviewMsg === CONNECTED && settings.show_performance) {
        postData2Webview('showPerformance', {});
      }
    }
    if (type === 'exit') {
      handleExit();
    }
    if (type === 'timeoutExit') {
      /* Timeout, almost is connectionstate is failed,
         this situation we should refresh all tokens to make new connection.
       */
      handleTimeoutExit();
    }
    if (type === 'sendChatSdp') {
      if (streamApi) {
        streamApi.sendChatSdp(webviewMsg).then(sdpResponse => {
          log.info('sendChatSdp.exchangeResponse:', sdpResponse);
          const sdpDetails = JSON.parse(sdpResponse.exchangeResponse);
          postData2Webview('sendChatSdpEnd', sdpDetails);
        });
      }
    }
  };

  const handleToggleWebviewPerformance = () => {
    console.log('showPerformance:', showPerformance);
    if (!showPerformance) {
      postData2Webview('showPerformance', {});
    } else {
      postData2Webview('hidePerformance', {});
    }
  };

  const requestVirtualGamepad = () => {
    const customGamepadType = settings.virtual_gamead_type;
    // Close
    if (showVirtualGamepad) {
      setShowVirtualGamepad(false);
      // Legacy
      if (customGamepadType === 0) {
        if (settings.gamepad_kernal !== 'Native') {
          timer.current && clearInterval(timer.current);
        }
      } else {
        // Canvas
        postData2Webview('hideGamepad', {});
      }
    } else {
      setShowVirtualGamepad(true);
      if (customGamepadType === 0) {
        if (settings.gamepad_kernal !== 'Native') {
          timer.current = setInterval(() => {
            postData2Webview('gamepad', gpState);
          }, 1000 / settings.polling_rate);
        }
      } else {
        // Canvas
        postData2Webview('showGamepad', {});
      }
    }
  };

  const requestExit = () => {
    setShowPerformance(false);
    setShowVirtualGamepad(false);
    postData2Webview('hidePerformance', {});
    postData2Webview('hideGamepad', {});
    postData2Webview('disconnect', {});
    setShowModal(false);
  };

  const background = {
    borderless: false,
    color: 'rgba(255, 255, 255, 0.2)',
    foreground: true,
  };

  const handleDisplayOptionsChange = React.useCallback(
    options => {
      postData2Webview('refreshVideo', options);
      settings.display_options = options;
      // setSettings(settings);
      saveSettings(settings);
    },
    [settings],
  );

  const handleFSRDisplayOptionsChange = React.useCallback(
    options => {
      postData2Webview('adjustSharpness', options.sharpness);
      settings.fsr_display_options = options;
      saveSettings(settings);
    },
    [settings],
  );

  return (
    <>
      <Portal>
        <Modal
          visible={showTipsModal}
          onDismiss={() => setShowTipsModal(false)}
          contentContainerStyle={styles.modal}>
          <Card>
            <Card.Content>
              <Text style={{textAlign: 'center'}}>
                当前版本暂只支持虚拟控制器和部分支持HID协议的有线控制器(如原装xbx控制器/x5Lite等)
              </Text>
              <Button
                style={{marginTop: 10}}
                onPress={() => setShowTipsModal(false)}>
                {t('Confirm')}
              </Button>
            </Card.Content>
          </Card>
        </Modal>
      </Portal>

      <Portal>
        <Modal
          visible={showMessageModal}
          onDismiss={() => {
            setShowMessageModal(false);
          }}
          contentContainerStyle={styles.modal}>
          <Card>
            <Card.Content>
              <TextInput
                label={t('Text')}
                value={message}
                onChangeText={text => setMessage(text)}
              />
              <Button
                mode="contained"
                loading={messageSending}
                style={{marginTop: 10}}
                onPress={handleSendMessage}>
                {t('Send')}
              </Button>
            </Card.Content>
          </Card>
        </Modal>
      </Portal>

      <Portal>
        <Modal
          visible={showModal}
          onDismiss={() => handleCloseModal()}
          contentContainerStyle={styles.modal}>
          <Card>
            <Card.Content>
              <ScrollView style={{maxHeight: modalMaxHeight}}>
                <List.Section>
                  {connectState === CONNECTED &&
                    !isMock &&
                    !settings.isDemo && (
                      <List.Item
                        title={t('Toggle Performance')}
                        background={background}
                        onPress={() => {
                          if (settings.gamepad_kernal === 'Web') {
                            setShowPerformance(!showPerformance);
                            setTimeout(() => {
                              handleToggleWebviewPerformance();
                            }, 100);
                          } else {
                            setShowPerformance(!showPerformance);
                          }
                          handleCloseModal();
                        }}
                      />
                    )}

                  {connectState === CONNECTED &&
                    !isMock &&
                    !settings.isDemo && (
                      <List.Item
                        title={t('Toggle Virtual Controller')}
                        background={background}
                        onPress={() => {
                          requestVirtualGamepad();
                          handleCloseModal();
                        }}
                      />
                    )}

                  {connectState === CONNECTED &&
                    !isMock &&
                    !settings.isDemo && (
                      <List.Item
                        title={t('Press Nexus')}
                        background={background}
                        onPress={() => {
                          if (settings.gamepad_kernal === 'Native') {
                            gpState.Nexus = 1;
                            setTimeout(() => {
                              gpState.Nexus = 0;
                            }, 120);
                          } else {
                            postData2Webview('pressNexus', {});
                          }
                          handleCloseModal();
                        }}
                      />
                    )}
                  {connectState === CONNECTED &&
                    !isMock &&
                    !settings.isDemo &&
                    route.params?.streamType !== 'cloud' && (
                      <List.Item
                        title={t('Long press Nexus')}
                        background={background}
                        onPress={() => {
                          if (settings.gamepad_kernal === 'Native') {
                            gpState.Nexus = 1;
                            setTimeout(() => {
                              gpState.Nexus = 0;
                            }, 1000);
                          } else {
                            postData2Webview('longPressNexus', {});
                          }
                          handleCloseModal();
                        }}
                      />
                    )}

                  {/* {connectState === CONNECTED &&
                    !isMock &&
                    !settings.isDemo &&
                    route.params?.streamType !== 'cloud' && (
                      <List.Item
                        title={t('Send text')}
                        background={background}
                        onPress={() => {
                          setShowMessageModal(true);
                          handleCloseModal();
                        }}
                      />
                    )} */}

                  <List.Item
                    title={t('Disconnect')}
                    background={background}
                    onPress={requestExit}
                  />
                  <List.Item
                    title={t('Cancel')}
                    background={background}
                    onPress={() => handleCloseModal()}
                  />
                </List.Section>
              </ScrollView>
            </Card.Content>
          </Card>
        </Modal>
      </Portal>

      {/* {settings.show_menu && (
        <View style={styles.quickMenu}>
          <IconButton
            icon="menu"
            size={28}
            onPress={() => {
              setShowModal(true);
            }}
          />
        </View>
      )} */}

      <View style={{flex: 1}}>
        {showWebview && (
          <WebView
            ref={instance => {
              webviewRef.current = instance;
            }}
            source={{uri: 'resource://rawfile/stream/index.html'}}
            startInLoadingState={true}
            renderLoading={() => <Spinner loading={true} cancelable={true} />}
            originWhitelist={['*']}
            javaScriptEnabled={true}
            ignoreSilentHardwareSwitch={true}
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
    </>
  );
}

const styles = StyleSheet.create({
  card: {
    width: 300,
    padding: 5,
  },
  modal: {
    // backgroundColor: 'rgba(0, 0, 0, 0.5)',
    marginLeft: '28%',
    marginRight: '28%',
  },
  title: {
    paddingBottom: 10,
  },
  content: {
    paddingTop: 10,
  },
  quickMenu: {
    position: 'absolute',
    right: 5,
    bottom: 5,
    zIndex: 10,
    opacity: 0.8,
  },
});

export default StreamScreen;
