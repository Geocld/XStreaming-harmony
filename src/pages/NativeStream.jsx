import React from 'react';
import {Alert, BackHandler, StyleSheet, View} from 'react-native';
import {Button} from 'react-native-paper';
import {MediaStream, RTCView, RTCRtpReceiver} from 'react-native-webrtc';
import Orientation from 'react-native-orientation-locker';
import {useSelector} from 'react-redux';
import {useTranslation} from 'react-i18next';
import Spinner from '../components/Spinner';
import XcloudApi from '../xCloud';
import {getSettings} from '../store/settingStore';
import webRTCClient from '../webrtc';
import {debugFactory} from '../utils/debug';

const log = debugFactory('NativeStreamScreen');

const CONNECTED = 'connected';
const CLOSED = 'closed';
const FAILED = 'failed';
const STOP_STREAM_TIMEOUT_MS = 5000;
const DEFAULT_SUPPORTED_SYSTEM_UIS = [10, 19, 31, 27, 32, -44, 40, 41, -43];

const handleNoopStreamingMessage = message => {
  if (message?.isTransaction && message?.completion) {
    message.completion.complete({});
  }
  return true;
};

const logNativeStream = (...args) => {
  console.log('xstreamingLog [NativeStream]', ...args);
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
  const isConnectedRef = React.useRef(false);

  const webrtcClientRef = React.useRef(null);
  const remoteStreamRef = React.useRef(null);
  const frameTimerRef = React.useRef(null);
  const keyframeTimerRef = React.useRef(null);
  const streamApiRef = React.useRef(null);
  const keepaliveTimerRef = React.useRef(null);
  const exitStartedRef = React.useRef(false);
  const startStartedRef = React.useRef(false);

  const cleanup = React.useCallback(async () => {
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

    webrtcClientRef.current?.close();
    webrtcClientRef.current = null;
    remoteStreamRef.current = null;
    isConnectedRef.current = false;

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

    Orientation.unlockAllOrientations();
  }, []);

  const handleExit = React.useCallback(async () => {
    if (exitStartedRef.current) {
      return;
    }
    exitStartedRef.current = true;
    setLoading(true);
    setLoadingText(t('Disconnecting...'));
    await cleanup();
    navigation.navigate('Home', {needRefresh: true});
  }, [cleanup, navigation, t]);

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
      client.setRumbleHandler(() => {});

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
        } else if (
          !exitStartedRef.current &&
          state === FAILED &&
          isConnectedRef.current
        ) {
          Alert.alert(t('Warning'), t('Reconnected failed'), [
            {
              text: t('Confirm'),
              onPress: handleExit,
            },
          ]);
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

      const settings = route.params?.settings || getSettings();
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
    startKeepalive,
    t,
  ]);

  React.useEffect(() => {
    startNativeStream();

    const backSubscription = BackHandler.addEventListener(
      'hardwareBackPress',
      () => {
        handleExit();
        return true;
      },
    );

    return () => {
      backSubscription.remove();
      cleanup();
    };
  }, [cleanup, handleExit, startNativeStream]);

  return (
    <View style={styles.container}>
      <RTCView
        style={styles.video}
        objectFit="contain"
        streamURL={remote}
        zOrder={0}
        onDimensionsChange={event => {
          logNativeStream('RTCView dimensionsChange:', event?.nativeEvent);
        }}
      />

      {loading ? (
        <View style={styles.loadingPanel} pointerEvents="none">
          <Spinner loading={loading} text={loadingText} />
        </View>
      ) : null}

      <View style={styles.actions}>
        <Button mode="contained" onPress={handleExit}>
          {t('Exit')}
        </Button>
      </View>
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
  loadingPanel: {
    ...StyleSheet.absoluteFillObject,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: 24,
  },
  loadingText: {
    marginTop: 16,
    color: '#fff',
    textAlign: 'center',
  },
  stateText: {
    marginTop: 8,
    color: '#999',
  },
  actions: {
    position: 'absolute',
    top: 24,
    right: 24,
  },
});

export default NativeStreamScreen;
