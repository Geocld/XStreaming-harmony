import React from 'react';
import {
  Alert,
  BackHandler,
  DeviceEventEmitter,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import {Card, List, Modal, Portal} from 'react-native-paper';
import {MediaStream, RTCView, RTCRtpReceiver} from 'react-native-webrtc';
import {Wander} from 'react-native-animated-spinkit';
import Orientation from 'react-native-orientation-locker';
import {useSelector} from 'react-redux';
import {useTranslation} from 'react-i18next';
import NativeVirtualGamepad from '../components/NativeVirtualGamepad';
import NativeTouchOverlay from '../components/NativeTouchOverlay';
import PerfPanel from '../components/PerfPanel';
import QuickMenuButton from '../components/QuickMenuButton';
import XcloudApi from '../xCloud';
import {getSettings} from '../store/settingStore';
import webRTCClient from '../webrtc';
import {debugFactory} from '../utils/debug';
import {
  createRumbleHandler,
  maybeVibrateVirtualGamepadPress,
  subscribePhysicalGamepad,
} from '../input/gamepadInput';
import {RTNXal} from 'rtn-xal';

const log = debugFactory('NativeStreamScreen');

const CONNECTED = 'connected';
const CLOSED = 'closed';
const FAILED = 'failed';
const STOP_STREAM_TIMEOUT_MS = 5000;
const DEFAULT_SUPPORTED_SYSTEM_UIS = [10, 19, 31, 27, 32, -44, 40, 41, -43];
const LOADING_COLOR = '#107C10';
const DEFAULT_VIDEO_ASPECT_RATIO = 16 / 9;

const createGamepadState = () => ({
  GamepadIndex: 0,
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
  LeftThumbXAxis: 0,
  LeftThumbYAxis: 0,
  RightThumbXAxis: 0,
  RightThumbYAxis: 0,
});

const handleNoopStreamingMessage = message => {
  if (message?.isTransaction && message?.completion) {
    message.completion.complete({});
  }
  return true;
};

const logNativeStream = (...args) => {
  console.log('xstreamingLog [NativeStream]', ...args);
};

const getRTCObjectFit = videoFormat => {
  if (videoFormat === 'Stretch' || videoFormat?.includes?.(':')) {
    return 'fill';
  }
  if (videoFormat === 'Zoom') {
    return 'cover';
  }
  return 'contain';
};

const getVideoAspectRatio = videoFormat => {
  if (typeof videoFormat !== 'string' || !videoFormat.includes(':')) {
    return DEFAULT_VIDEO_ASPECT_RATIO;
  }

  const [ratioWidth, ratioHeight] = videoFormat
    .split(':')
    .map(value => Number.parseFloat(value));
  if (ratioWidth > 0 && ratioHeight > 0) {
    return ratioWidth / ratioHeight;
  }

  return DEFAULT_VIDEO_ASPECT_RATIO;
};

const resolveVideoStyle = (layout, videoFormat) => {
  if (
    !videoFormat ||
    videoFormat === 'Stretch' ||
    videoFormat === 'Zoom' ||
    !layout.width ||
    !layout.height
  ) {
    return styles.video;
  }

  const videoAspect = getVideoAspectRatio(videoFormat);
  const containerAspect = layout.width / layout.height;
  if (videoAspect > containerAspect) {
    return [styles.video, {height: layout.width / videoAspect}];
  }

  return [styles.video, {width: layout.height * videoAspect}];
};

const setCodec = (sdp, settings) => {
  const codec = settings.codec;
  const codecArr = codec.split('-');
  const mimeType = codecArr[0];
  const profiles = codecArr[1];

  if (!mimeType || !profiles) {
    return sdp;
  }

  const capabilities = RTCRtpReceiver.getCapabilities('video');
  if (capabilities === null) {
    return sdp;
  }

  const codecs = capabilities.codecs;
  const prefCodecs = [];
  for (let i = 0; i < codecs.length; i++) {
    if (codecs[i].mimeType === mimeType) {
      if (profiles.length > 0) {
        for (let j = 0; j < profiles.length; j++) {
          if (
            codecs[i].sdpFmtpLine?.indexOf(
              'profile-level-id=' + profiles[j],
            ) !== -1
          ) {
            prefCodecs.push(codecs[i]);
          }
        }
      } else {
        prefCodecs.push(codecs[i]);
      }
    }
  }

  if (prefCodecs.length === 0) {
    return sdp;
  }

  if (mimeType.indexOf('H264') > -1) {
    const h264Pattern = /a=fmtp:(\d+).*profile-level-id=([0-9a-f]{6})/g;
    const profilePrefix = profiles[0];
    const preferredCodecIds = [];
    const matches = sdp.matchAll(h264Pattern) || [];
    for (const match of matches) {
      const id = match[1];
      const profileId = match[2];

      if (profileId.startsWith(profilePrefix)) {
        preferredCodecIds.push(id);
      }
    }
    if (!preferredCodecIds.length) {
      return sdp;
    }

    const lines = sdp.split('\r\n');
    for (let lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      const line = lines[lineIndex];
      if (!line.startsWith('m=video')) {
        continue;
      }

      const tmp = line.trim().split(' ');
      let ids = tmp.slice(3);
      ids = ids.filter(item => !preferredCodecIds.includes(item));
      ids = preferredCodecIds.concat(ids);
      lines[lineIndex] = tmp.slice(0, 3).concat(ids).join(' ');

      break;
    }

    return lines.join('\r\n');
  }

  return sdp;
};

function NativeStreamScreen({navigation, route}) {
  const {t} = useTranslation();
  const authentication = useSelector(state => state.authentication);
  const streamingTokens = useSelector(state => state.streamingTokens);

  const [remote, setRemote] = React.useState('');
  const [loading, setLoading] = React.useState(true);
  const [loadingText, setLoadingText] = React.useState('');
  const [connectState, setConnectState] = React.useState('');
  const [showModal, setShowModal] = React.useState(false);
  const [showVirtualGamepad, setShowVirtualGamepad] = React.useState(false);
  const [performance, setPerformance] = React.useState({});
  const [videoLayout, setVideoLayout] = React.useState({width: 0, height: 0});
  const [showPerformance, setShowPerformance] = React.useState(false);
  const [settings, setSettings] = React.useState(
    route.params?.settings || getSettings(),
  );
  const isConnectedRef = React.useRef(false);

  const webrtcClientRef = React.useRef(null);
  const remoteStreamRef = React.useRef(null);
  const frameTimerRef = React.useRef(null);
  const keyframeTimerRef = React.useRef(null);
  const focusTimerRef = React.useRef(null);
  const performanceTimerRef = React.useRef(null);
  const streamApiRef = React.useRef(null);
  const keepaliveTimerRef = React.useRef(null);
  const nexusTimerRef = React.useRef(null);
  const nexusPressedRef = React.useRef(false);
  const lastGamepadStateRef = React.useRef(createGamepadState());
  const exitStartedRef = React.useRef(false);
  const startStartedRef = React.useRef(false);
  const settingsRef = React.useRef(settings);
  const restoreLoadingAfterModalRef = React.useRef(false);

  const sendGamepadState = React.useCallback(state => {
    const nextState = {
      ...createGamepadState(),
      ...(state || {}),
      Nexus: nexusPressedRef.current ? 1 : state?.Nexus || 0,
    };
    lastGamepadStateRef.current = nextState;
    webrtcClientRef.current?.setGamepadState(nextState);
  }, []);

  const clearGamepadState = React.useCallback(() => {
    const nextState = createGamepadState();
    lastGamepadStateRef.current = nextState;
    webrtcClientRef.current?.setGamepadState(nextState);
  }, []);

  const cleanup = React.useCallback(async () => {
    if (nexusTimerRef.current) {
      clearTimeout(nexusTimerRef.current);
      nexusTimerRef.current = null;
    }
    nexusPressedRef.current = false;
    lastGamepadStateRef.current = createGamepadState();
    if (keepaliveTimerRef.current) {
      clearInterval(keepaliveTimerRef.current);
      keepaliveTimerRef.current = null;
    }
    if (frameTimerRef.current) {
      clearInterval(frameTimerRef.current);
      frameTimerRef.current = null;
    }
    if (keyframeTimerRef.current) {
      clearInterval(keyframeTimerRef.current);
      keyframeTimerRef.current = null;
    }
    if (focusTimerRef.current) {
      clearInterval(focusTimerRef.current);
      focusTimerRef.current = null;
    }
    if (performanceTimerRef.current) {
      clearInterval(performanceTimerRef.current);
      performanceTimerRef.current = null;
    }

    webrtcClientRef.current?.close();
    webrtcClientRef.current = null;
    remoteStreamRef.current = null;
    isConnectedRef.current = false;
    setShowVirtualGamepad(false);
    setShowPerformance(false);
    setPerformance({});

    const streamApi = streamApiRef.current;
    streamApiRef.current = null;
    if (streamApi) {
      try {
        await Promise.race([
          streamApi.stopStream(),
          new Promise((_, reject) => {
            setTimeout(() => {
              reject(new Error('STOP_STREAM_TIMEOUT'));
            }, STOP_STREAM_TIMEOUT_MS);
          }),
        ]);
      } catch (error) {
        log.error('stopStream failed:', error);
      }
    }

    RTNXal?.sendCommand(0, 0, 0, 0);
    RTNXal?.setNativeGamepadMode?.(false);
    RTNXal?.setKeepScreenOn?.(false);
    if (settingsRef.current?.bind_usb_device) {
      RTNXal?.stopUsb();
    }
    Orientation.unlockAllOrientations();
  }, []);

  const handleExit = React.useCallback(async () => {
    if (exitStartedRef.current) {
      return;
    }
    exitStartedRef.current = true;
    setLoading(true);
    setLoadingText(t('Disconnecting...'));
    clearGamepadState();
    await cleanup();
    navigation.navigate('Home', {needRefresh: true});
  }, [cleanup, clearGamepadState, navigation, t]);

  const startKeepalive = React.useCallback(streamApi => {
    if (keepaliveTimerRef.current) {
      return;
    }

    const intervalMs = streamApi.getKeepaliveIntervalMs?.() ?? 20 * 1000;
    keepaliveTimerRef.current = setInterval(() => {
      streamApi
        .sendKeepalive()
        .then(result => {
          log.info('StartStream keepalive:', JSON.stringify(result));
        })
        .catch(error => {
          log.error('Failed to send keepalive:', JSON.stringify(error));
        });
    }, intervalMs);
  }, []);

  const createStreamApi = React.useCallback(() => {
    const streamType = route.params?.streamType === 'cloud' ? 'cloud' : 'home';
    const token =
      streamType === 'cloud'
        ? streamingTokens.xCloudToken
        : streamingTokens.xHomeToken;

    if (!token) {
      throw new Error(t('Streaming permission check failed'));
    }

    return new XcloudApi(
      token.getDefaultRegion().baseUri,
      token.data.gsToken,
      streamType,
      authentication,
    );
  }, [
    authentication,
    route.params?.streamType,
    streamingTokens.xCloudToken,
    streamingTokens.xHomeToken,
    t,
  ]);

  const sendFrameMetadata = React.useCallback(client => {
    client.getChannelProcessor('input')?.addProcessedFrame({
      serverDataKey: new Date().getTime(),
      firstFramePacketArrivalTimeMs: 9954.2,
      frameSubmittedTimeMs: 9954.2,
      frameDecodedTimeMs: 10033,
      frameRenderedTimeMs: 10033,
      expectedDisplayTime: 10034,
    });
  }, []);

  const startKeyframeRequests = React.useCallback(client => {
    if (keyframeTimerRef.current) {
      return;
    }

    let retryCount = 0;
    const requestKeyframe = () => {
      retryCount += 1;
      logNativeStream('request video keyframe:', {
        retryCount,
        hasControlChannel: !!client.getChannelProcessor('control'),
      });
      client.requestVideoKeyframe(false);

      if (retryCount >= 6 && keyframeTimerRef.current) {
        clearInterval(keyframeTimerRef.current);
        keyframeTimerRef.current = null;
      }
    };

    setTimeout(requestKeyframe, 500);
    keyframeTimerRef.current = setInterval(requestKeyframe, 1500);
  }, []);

  const createWebRTCClient = React.useCallback(
    (settings, streamApi) => {
      const client = new webRTCClient();

      client.init();
      remoteStreamRef.current = new MediaStream(undefined);

      client.setPollRate(settings.polling_rate);
      client.setMaxTouchPoints(settings.native_touch ? 10 : 0);
      client.setSupportedSystemUis(DEFAULT_SUPPORTED_SYSTEM_UIS);
      client.setSystemUiHandler(handleNoopStreamingMessage);
      client.setMessageHandler(handleNoopStreamingMessage);
      client.setRumbleHandler(createRumbleHandler(settings, RTNXal));

      if (settings.coop) {
        client.setCoop();
      }

      client.setTrackHandler(event => {
        logNativeStream('track event:', {
          kind: event?.track?.kind,
          id: event?.track?.id,
          readyState: event?.track?.readyState,
          muted: event?.track?.muted,
          streamCount: event?.streams?.length || 0,
          hasStreamUrl: !!event?.streams?.[0]?.toURL,
          connected: isConnectedRef.current,
        });

        const eventStream = event.streams?.[0];
        if (eventStream?.toURL) {
          logNativeStream('track event streamURL:', eventStream.toURL());
        }

        const track = event.track;
        if (!remoteStreamRef.current) {
          remoteStreamRef.current = new MediaStream();
        }

        if (track) {
          remoteStreamRef.current.addTrack(track);
          logNativeStream('track added to manual stream:', {
            streamURL: remoteStreamRef.current.toURL?.(),
            kind: track.kind,
            id: track.id,
          });
        }

        if (isConnectedRef.current && remoteStreamRef.current?.toURL) {
          const streamURL = remoteStreamRef.current.toURL();
          logNativeStream('set remote from manual MediaStream:', streamURL);
          setRemote(streamURL);
          setLoading(false);
          startKeyframeRequests(client);
        }
      });
      client.setSdpHandler((_client, offer) => {
        streamApi
          .sendChatSdp(offer)
          .then(sdpResponse => {
            const sdpDetails = JSON.parse(sdpResponse.exchangeResponse);
            client.setRemoteOffer(sdpDetails.sdp);
          })
          .catch(error => {
            log.error('ChatSDP Exchange error:', error);
          });
      });
      client.setConnectedHandler(state => {
        logNativeStream('connection state:', state, {
          hasRemoteStream: !!remoteStreamRef.current,
          hasRemoteUrl: !!remoteStreamRef.current?.toURL,
        });
        setConnectState(state);
        if (state === CONNECTED) {
          setLoadingText(t(CONNECTED));
          isConnectedRef.current = true;
          if (settings.show_virtual_gamead) {
            setShowVirtualGamepad(true);
          }
          if (settings.show_performance) {
            setShowPerformance(true);
          }
          if (remoteStreamRef.current?.toURL) {
            const streamURL = remoteStreamRef.current.toURL();
            logNativeStream('set remote on connected:', streamURL);
            setRemote(streamURL);
            setLoading(false);
            startKeyframeRequests(client);
          } else {
            logNativeStream('connected but remote stream is not ready');
          }

          setTimeout(() => {
            sendFrameMetadata(client);
          }, 2000);

          if (!frameTimerRef.current) {
            frameTimerRef.current = setInterval(() => {
              sendFrameMetadata(client);
            }, 10 * 1000);
          }

          startKeepalive(streamApi);
        } else if (
          !exitStartedRef.current &&
          state === CLOSED &&
          isConnectedRef.current
        ) {
          Alert.alert(t('Warning'), t('Streaming is closed'), [
            {
              text: t('Confirm'),
              onPress: handleExit,
            },
          ]);
        } else if (state === FAILED) {
          if (isConnectedRef.current) {
            Alert.alert(t('Warning'), t('Reconnected failed'), [
              {
                text: t('Confirm'),
                onPress: handleExit,
              },
            ]);
          } else {
            Alert.alert(t('Warning'), t('NAT failed'), [
              {
                text: t('Confirm'),
                style: 'default',
                onPress: handleExit,
              },
            ]);
          }
        }
      });

      return client;
    },
    [handleExit, sendFrameMetadata, startKeepalive, startKeyframeRequests, t],
  );

  const startNativeStream = React.useCallback(async () => {
    if (startStartedRef.current) {
      return;
    }
    startStartedRef.current = true;

    try {
      Orientation.lockToLandscape();
      RTNXal?.setKeepScreenOn?.(true);

      const settings = route.params?.settings || getSettings();
      setSettings(settings);
      settingsRef.current = settings;
      RTNXal?.setNativeGamepadMode?.(true);
      if (settings.bind_usb_device) {
        RTNXal?.startUsb();
      }
      RTNXal?.focus?.();
      if (!focusTimerRef.current) {
        focusTimerRef.current = setInterval(() => {
          RTNXal?.focus?.();
        }, 16);
      }
      const streamApi = createStreamApi();
      streamApiRef.current = streamApi;

      setLoading(true);
      setLoadingText(t('Connecting...'));
      logNativeStream('start native stream:', {
        sessionId: route.params?.sessionId,
        streamType: route.params?.streamType || 'home',
        resolution: settings.resolution,
      });
      const client = createWebRTCClient(settings, streamApi);
      webrtcClientRef.current = client;

      await streamApi.startSession(
        route.params?.sessionId,
        settings.resolution,
      );
      if (exitStartedRef.current) {
        return;
      }
      logNativeStream('startSession success');

      setLoadingText(
        t('Configuration obtained successfully, initiating offer...'),
      );
      const offer = await client.createOffer();
      logNativeStream('local offer created:', {
        sdpLength: offer?.sdp?.length || 0,
        iceCandidates: client.getIceCandidates().length,
      });
      if (settings.codec) {
        offer.sdp = setCodec(offer.sdp, settings);
        logNativeStream('codec preference applied:', settings.codec);
      }

      const sdpResponse = await streamApi.sendSDPOffer(offer);
      if (exitStartedRef.current) {
        return;
      }
      const sdpDetails = JSON.parse(sdpResponse.exchangeResponse);
      logNativeStream('remote offer received:', {
        sdpLength: sdpDetails?.sdp?.length || 0,
      });
      setLoadingText(t('Remote offer retrieved successfully...'));
      await client.setRemoteOffer(sdpDetails.sdp);
      logNativeStream('remote offer set');

      setLoadingText(t('Ready to send ICE...'));
      if (exitStartedRef.current) {
        return;
      }
      const iceDetails = await streamApi.sendICECandidates(
        client.getIceCandidates(),
      );
      logNativeStream('ice exchanged:', {
        localCandidates: client.getIceCandidates().length,
        remoteCandidates: Array.isArray(iceDetails) ? iceDetails.length : 0,
      });
      client.setIceCandidates(iceDetails);
      setLoadingText(t('Exchange ICE successfully...'));
    } catch (error) {
      log.error('Native stream failed:', error);
      setLoading(false);
      Alert.alert(t('Warning'), String(error?.message || error), [
        {
          text: t('Confirm'),
          onPress: handleExit,
        },
      ]);
    }
  }, [
    createWebRTCClient,
    createStreamApi,
    handleExit,
    route.params?.sessionId,
    route.params?.settings,
    route.params?.streamType,
    t,
  ]);

  React.useEffect(() => {
    startNativeStream();

    return () => {
      cleanup();
    };
  }, [cleanup, startNativeStream]);

  React.useEffect(() => {
    const physicalGamepadSubscription = subscribePhysicalGamepad(state => {
      if (!state || !webrtcClientRef.current) {
        return;
      }
      const gamepadIndex = settingsRef.current?.coop
        ? Math.max(0, Math.min(1, Number(state.GamepadIndex) || 0))
        : 0;
      const shouldInvertUsbYAxis =
        settingsRef.current?.bind_usb_device && state.IsUsb;
      const leftThumbYAxis = shouldInvertUsbYAxis
        ? -state.LeftThumbYAxis
        : state.LeftThumbYAxis;
      const rightThumbYAxis = shouldInvertUsbYAxis
        ? -state.RightThumbYAxis
        : state.RightThumbYAxis;
      sendGamepadState({
        ...state,
        GamepadIndex: gamepadIndex,
        LeftThumbYAxis: leftThumbYAxis,
        RightThumbYAxis: rightThumbYAxis,
      });
    });

    const nativeGamepadSubscription = DeviceEventEmitter.addListener(
      'NativeVirtualGamepadReport',
      event => {
        const state = event?.params;
        if (!state || !webrtcClientRef.current || !showVirtualGamepad) {
          return;
        }
        maybeVibrateVirtualGamepadPress(lastGamepadStateRef.current, state);
        sendGamepadState(state);
      },
    );

    return () => {
      physicalGamepadSubscription.remove();
      nativeGamepadSubscription.remove();
    };
  }, [sendGamepadState, showVirtualGamepad]);

  const handleOpenModal = React.useCallback(() => {
    restoreLoadingAfterModalRef.current = loading && connectState !== CONNECTED;
    if (restoreLoadingAfterModalRef.current) {
      setLoading(false);
    }
    setShowModal(true);
  }, [connectState, loading]);

  const handleCloseModal = React.useCallback(() => {
    setShowModal(false);
    if (restoreLoadingAfterModalRef.current && connectState !== CONNECTED) {
      setLoading(true);
    }
    restoreLoadingAfterModalRef.current = false;
  }, [connectState]);

  React.useEffect(() => {
    const beforeRemoveSubscription = navigation.addListener(
      'beforeRemove',
      event => {
        if (event.data.action.type !== 'GO_BACK') {
          return;
        }
        event.preventDefault();
        handleOpenModal();
      },
    );

    const backSubscription = BackHandler.addEventListener(
      'hardwareBackPress',
      () => {
        if (showModal) {
          handleCloseModal();
        } else {
          handleOpenModal();
        }
        return true;
      },
    );

    return () => {
      beforeRemoveSubscription();
      backSubscription.remove();
    };
  }, [handleCloseModal, handleOpenModal, navigation, showModal]);

  React.useEffect(() => {
    if (showModal) {
      clearGamepadState();
    }
  }, [clearGamepadState, showModal]);

  React.useEffect(() => {
    if (
      connectState !== CONNECTED ||
      !showPerformance ||
      !webrtcClientRef.current ||
      typeof webrtcClientRef.current.getStreamState !== 'function'
    ) {
      if (performanceTimerRef.current) {
        clearInterval(performanceTimerRef.current);
        performanceTimerRef.current = null;
      }
      return;
    }

    const updatePerformance = () => {
      webrtcClientRef.current
        ?.getStreamState()
        .then(result => {
          setPerformance(result || {});
        })
        .catch(error => {
          log.error('getStreamState failed:', error);
        });
    };

    updatePerformance();
    performanceTimerRef.current = setInterval(updatePerformance, 1000);

    return () => {
      if (performanceTimerRef.current) {
        clearInterval(performanceTimerRef.current);
        performanceTimerRef.current = null;
      }
    };
  }, [connectState, showPerformance]);

  const handleTogglePerformance = React.useCallback(() => {
    setShowPerformance(!showPerformance);
    handleCloseModal();
  }, [handleCloseModal, showPerformance]);

  const handleToggleVirtualGamepad = React.useCallback(() => {
    if (showVirtualGamepad) {
      clearGamepadState();
    }
    setShowVirtualGamepad(!showVirtualGamepad);
    handleCloseModal();
  }, [clearGamepadState, handleCloseModal, showVirtualGamepad]);

  const handleNexusPress = React.useCallback(
    durationMs => {
      if (nexusTimerRef.current) {
        clearTimeout(nexusTimerRef.current);
        nexusTimerRef.current = null;
      }

      nexusPressedRef.current = true;
      const pressState = {
        ...createGamepadState(),
        ...lastGamepadStateRef.current,
        Nexus: 1,
      };
      lastGamepadStateRef.current = pressState;
      webrtcClientRef.current?.setGamepadState(pressState);
      handleCloseModal();

      nexusTimerRef.current = setTimeout(() => {
        nexusPressedRef.current = false;
        const releaseState = {
          ...createGamepadState(),
          ...lastGamepadStateRef.current,
          Nexus: 0,
        };
        lastGamepadStateRef.current = releaseState;
        webrtcClientRef.current?.setGamepadState(releaseState);
        nexusTimerRef.current = null;
      }, durationMs);
    },
    [handleCloseModal],
  );

  const handleDisconnectFromMenu = React.useCallback(() => {
    restoreLoadingAfterModalRef.current = false;
    setShowModal(false);
    handleExit();
  }, [handleExit]);

  const handleNativePointerInput = React.useCallback(event => {
    if (!settingsRef.current?.native_touch) {
      return;
    }

    webrtcClientRef.current
      ?.getChannelProcessor('input')
      ?.queuePointerInput([event]);
  }, []);

  const videoFormat = settings.native_touch ? '' : settings.video_format;
  const rtcObjectFit = getRTCObjectFit(videoFormat);
  const videoStyle = React.useMemo(
    () => resolveVideoStyle(videoLayout, videoFormat),
    [videoFormat, videoLayout],
  );

  return (
    <View style={styles.container}>
      <Portal>
        <Modal
          visible={showModal}
          onDismiss={handleCloseModal}
          contentContainerStyle={styles.modal}>
          <Card>
            <Card.Content>
              <ScrollView style={styles.modalList}>
                <List.Section>
                  {connectState === CONNECTED ? (
                    <List.Item
                      title={t('Toggle Performance')}
                      onPress={handleTogglePerformance}
                    />
                  ) : null}
                  {connectState === CONNECTED ? (
                    <List.Item
                      title={t('Toggle Virtual Controller')}
                      onPress={handleToggleVirtualGamepad}
                    />
                  ) : null}
                  {connectState === CONNECTED ? (
                    <List.Item
                      title={t('Press Nexus')}
                      onPress={() => handleNexusPress(120)}
                    />
                  ) : null}
                  {connectState === CONNECTED &&
                  route.params?.streamType !== 'cloud' ? (
                    <List.Item
                      title={t('Long press Nexus')}
                      onPress={() => handleNexusPress(1000)}
                    />
                  ) : null}
                  <List.Item
                    title={t('Disconnect')}
                    onPress={handleDisconnectFromMenu}
                  />
                  <List.Item title={t('Cancel')} onPress={handleCloseModal} />
                </List.Section>
              </ScrollView>
            </Card.Content>
          </Card>
        </Modal>
      </Portal>

      {settings.show_menu && !showModal ? (
        <View style={styles.quickMenu}>
          <QuickMenuButton onPress={handleOpenModal} />
        </View>
      ) : null}

      <View
        style={styles.videoContainer}
        onLayout={event => {
          const {width, height} = event.nativeEvent.layout;
          setVideoLayout(prev =>
            prev.width === width && prev.height === height
              ? prev
              : {width, height},
          );
        }}>
        <RTCView
          style={videoStyle}
          objectFit={rtcObjectFit}
          streamURL={remote}
          zOrder={0}
          onDimensionsChange={event => {
            logNativeStream('RTCView dimensionsChange:', event?.nativeEvent);
          }}
        />
        <NativeTouchOverlay
          enabled={!!settings.native_touch && connectState === CONNECTED}
          videoFormat=""
          onPointerInput={handleNativePointerInput}
        />
      </View>

      {showPerformance && !showModal ? (
        <PerfPanel performance={performance} />
      ) : null}

      {showVirtualGamepad && !showModal ? (
        <NativeVirtualGamepad
          style={styles.nativeGamepad}
          opacity={settings.virtual_gamepad_opacity ?? 0.7}
          joystickMode={settings.virtual_gamepad_joystick}
        />
      ) : null}

      {loading ? (
        <View style={styles.loadingPanel} pointerEvents="none">
          <Wander size={50} color={LOADING_COLOR} />
          {loadingText ? (
            <Text style={styles.loadingText}>{loadingText}</Text>
          ) : null}
        </View>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: '#000',
  },
  video: {
    width: '100%',
    height: '100%',
    backgroundColor: '#000',
  },
  videoContainer: {
    ...StyleSheet.absoluteFillObject,
    alignItems: 'center',
    backgroundColor: '#000',
    justifyContent: 'center',
  },
  nativeGamepad: {
    ...StyleSheet.absoluteFillObject,
    zIndex: 12,
  },
  quickMenu: {
    position: 'absolute',
    right: 16,
    bottom: 16,
    zIndex: 30,
  },
  modal: {
    marginLeft: '28%',
    marginRight: '28%',
  },
  modalList: {
    maxHeight: 320,
  },
  loadingPanel: {
    ...StyleSheet.absoluteFillObject,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: 24,
    zIndex: 20,
  },
  loadingText: {
    marginTop: 16,
    color: LOADING_COLOR,
    textAlign: 'center',
  },
  stateText: {
    marginTop: 8,
    color: '#999',
  },
});

export default NativeStreamScreen;
