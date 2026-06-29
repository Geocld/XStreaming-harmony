import React from 'react';
import {
  StyleSheet,
  View,
  Alert,
  StatusBar,
  FlatList,
  ScrollView,
  Dimensions,
  SafeAreaView,
} from 'react-native';
import {Text} from 'react-native-paper';
import Svg, {Circle, Path} from 'react-native-svg';
import Spinner from '../components/Spinner';
import {useIsFocused} from '@react-navigation/native';
import ConsoleItem from '../components/ConsoleItem';
import HomeItem from '../components/HomeItem';

import {useSelector, useDispatch} from 'react-redux';
import {useTranslation} from 'react-i18next';
import {getSettings, saveSettings} from '../store/settingStore';
import Authentication from '../Authentication';
import MsalAuthentication from '../MsalAuthentication';
import WebApi from '../web';
import XcloudApi from '../xCloud';
import {
  saveConsolesData,
  getConsolesData,
  isConsolesDataValid,
} from '../store/consolesStore';

import {debugFactory} from '../utils/debug';
import axios from 'axios';

const log = debugFactory('HomeScreen');
const MSAL = 'msal';

const CloudIcon = ({color}) => (
  <Svg width={40} height={40} viewBox="0 0 24 24">
    <Path
      fill={color}
      d="M19.35 10.04A7.49 7.49 0 0 0 12 4a7.5 7.5 0 0 0-6.9 4.56A5.72 5.72 0 0 0 0 14.25C0 17.43 2.57 20 5.75 20H19a5 5 0 0 0 .35-9.96ZM19 18H5.75A3.75 3.75 0 0 1 2 14.25a3.74 3.74 0 0 1 3.38-3.72l1.15-.11.45-1.07A5.5 5.5 0 0 1 12 6a5.48 5.48 0 0 1 5.39 4.42l.28 1.45 1.48.11A3 3 0 0 1 19 18Z"
    />
  </Svg>
);

const SettingsIcon = ({color}) => (
  <Svg width={40} height={40} viewBox="0 0 24 24">
    <Path
      fill={color}
      d="M19.43 12.98c.04-.32.07-.65.07-.98s-.02-.66-.07-.98l2.11-1.65c.19-.15.24-.42.12-.64l-2-3.46a.5.5 0 0 0-.61-.22l-2.49 1a7.28 7.28 0 0 0-1.69-.98L14.5 2.42A.5.5 0 0 0 14 2h-4a.5.5 0 0 0-.5.42l-.38 2.65c-.6.24-1.16.56-1.69.98l-2.49-1a.5.5 0 0 0-.61.22l-2 3.46a.5.5 0 0 0 .12.64l2.11 1.65c-.04.32-.06.65-.06.98s.02.66.06.98l-2.11 1.65a.5.5 0 0 0-.12.64l2 3.46c.12.22.38.31.61.22l2.49-1c.52.4 1.09.73 1.69.98l.38 2.65c.04.24.25.42.5.42h4c.25 0 .46-.18.5-.42l.38-2.65c.6-.24 1.16-.57 1.69-.98l2.49 1c.23.08.49 0 .61-.22l2-3.46a.5.5 0 0 0-.12-.64l-2.12-1.65Z"
    />
    <Circle cx={12} cy={12} r={3.25} fill="#FFFFFF" />
    <Circle cx={12} cy={12} r={1.9} fill={color} />
  </Svg>
);

function HomeScreen({navigation, route}) {
  const {t} = useTranslation();
  const [loading, setLoading] = React.useState(false);
  const [loadingText, setLoadingText] = React.useState('');
  const [xalUrl, setXalUrl] = React.useState('');
  const [consoles, setConsoles] = React.useState([]);
  const [isConnected, setIsConnected] = React.useState(true);
  const [currentConsoleId, setCurrentConsoleId] = React.useState('');
  const [showUsbWarnModal, setShowUsbWarnShowModal] = React.useState(false);
  const [numColumns, setNumColumns] = React.useState(2);

  const authentication = useSelector(state => state.authentication);
  const _authentication = React.useRef(authentication);

  const redirect = useSelector(state => state.redirect);
  const _redirect = React.useRef(redirect);

  const isLogined = useSelector(state => state.isLogined);
  const _isLogined = React.useRef(isLogined);

  const webToken = useSelector(state => state.webToken);
  const webTokenRef = React.useRef(null);

  const streamingTokens = useSelector(state => state.streamingTokens);

  const _xHomeApiRef = React.useRef(null);

  const dispatch = useDispatch();

  const isFocused = useIsFocused();
  const _isFocused = React.useRef(isFocused);

  const {width} = Dimensions.get('window');

  React.useEffect(() => {
    console.log('xstreamingLog Page loaded.');

    const updateLayout = () => {
      const {width: w, height: h} = Dimensions.get('window');
      setNumColumns(w > h ? 4 : 2);
    };

    updateLayout();
    const subscription = Dimensions.addEventListener('change', updateLayout);

    // const unsubscribe = NetInfo.addEventListener(state => {
    //   setIsConnected(state.isConnected);
    // });

    // Auth completed callback
    const authenticationCompleted = async (_streamingTokens, _webToken) => {
      console.log('xstreamingLog Authentication completed');
      webTokenRef.current = _webToken;
      // console.log('xstreamingLog AuthenticationCompleted streamingTokens:', streamingTokens);
      dispatch({
        type: 'SET_STREAMING_TOKEN',
        payload: _streamingTokens,
      });
      dispatch({
        type: 'SET_WEB_TOKEN',
        payload: _webToken,
      });
      dispatch({
        type: 'SET_LOGIN',
        payload: true,
      });
      _isLogined.current = true;

      setLoading(true);
      const webApi = new WebApi(_webToken);

      // setLoadingText(t('Fetching user info...'));
      try {
        // const _profile = await webApi.getUserProfileV2();
        // setProfile(_profile);
        // dispatch({
        //   type: 'SET_PROFILE',
        //   payload: _profile,
        // });
        setLoadingText(t('Fetching consoles...'));

        const _xHomeApi = new XcloudApi(
          _streamingTokens.xHomeToken.getDefaultRegion().baseUri,
          _streamingTokens.xHomeToken.data.gsToken,
          'home',
          () => {},
        );
        _xHomeApiRef.current = _xHomeApi;

        const cacheData = getConsolesData();

        if (cacheData && isConsolesDataValid(cacheData) && cacheData.consoles) {
          setConsoles(cacheData.consoles);
          setLoading(false);
        }

        let _consoles = await _xHomeApi.getConsoles();

        if (!_consoles.length) {
          _consoles = await webApi.getConsoles();
        }

        if (_consoles.length > 0) {
          setConsoles(_consoles);
          saveConsolesData({
            consoles: _consoles,
          });
        }
      } catch (e) {
        Alert.alert(t('Error'), e);
      }
      setLoading(false);
    };

    // Auth failed callback
    const authenticationFailed = msg => {
      setLoading(false);
      Alert.alert(t('Error'), t('AuthFailDesc') + msg, [
        {
          text: t('Confirm'),
          style: 'default',
          onPress: () => {
            // Restart application to relogin
            // RNRestart.restart();
          },
        },
      ]);
    };

    if (!isConnected) {
      Alert.alert(
        t('Warning'),
        t('Currently no network connection, please connect and try again'),
        [
          {
            text: t('Confirm'),
            style: 'default',
            onPress: () => {},
          },
        ],
      );
      return;
    } else {
      if (!_authentication.current) {
        console.log('xstreamingLog Authentication initial.');

        const settings = getSettings();
        _authentication.current = new Authentication(
          authenticationCompleted,
          authenticationFailed,
        );
        _authentication.current._tokenStore.load();
        if (
          settings.use_msal_login ||
          _authentication.current._tokenStore.getAuthenticationMethod() === MSAL
        ) {
          _authentication.current = new MsalAuthentication(
            authenticationCompleted,
            authenticationFailed,
          );
        }
        dispatch({
          type: 'SET_AUTHENTICATION',
          payload: _authentication.current,
        });
      }

      if (_isFocused.current) {
        console.log('xstreamingLog HomeScreen isFocused:', _isFocused.current);

        // Return from MSAL auth code screen
        if (route.params?.msalLoginSuccess) {
          if (!_isLogined.current) {
            _authentication.current = new MsalAuthentication(
              authenticationCompleted,
              authenticationFailed,
            );
            dispatch({
              type: 'SET_AUTHENTICATION',
              payload: _authentication.current,
            });
            setLoading(true);
            setLoadingText(
              t('Login successful, refreshing login credentials...'),
            );
            _authentication.current.checkAuthentication().then(isAuth => {
              if (!isAuth) {
                setLoading(false);
              }
            });
          }
        }
        // Return from Login screen
        else if (route.params?.xalUrl) {
          if (!_isLogined.current) {
            console.log(
              'xstreamingLog HomeScreen receive xalUrl:',
              route.params?.xalUrl,
            );
            setXalUrl(route.params.xalUrl);
            setLoading(true);
            setLoadingText(
              t('Login successful, refreshing login credentials...'),
            );
            if (!_authentication.current?.startAuthflow) {
              _authentication.current = new Authentication(
                authenticationCompleted,
                authenticationFailed,
              );
              dispatch({
                type: 'SET_AUTHENTICATION',
                payload: _authentication.current,
              });
            }
            _authentication.current.startAuthflow(
              _redirect.current,
              route.params.xalUrl,
            );
          }
        } else if (route.params?.needRefresh && webTokenRef.current) {
          if (!_xHomeApiRef.current) {
            return;
          }
          // Refresh silently
          // setLoading(true);
          // setLoadingText(t('Fetching consoles...'));

          const webApi = new WebApi(webTokenRef.current);
          _xHomeApiRef.current.getConsoles().then(_consoles => {
            if (!_consoles.length) {
              webApi.getConsoles().then(_consolesV1 => {
                if (_consolesV1.length) {
                  setConsoles(_consolesV1);
                }
              });
            } else {
              setConsoles(_consoles);
            }
          });
        } else if (!_isLogined.current) {
          setLoading(true);
          setLoadingText(t('Checking login status...'));
          _authentication.current
            .checkAuthentication()
            .then(isAuth => {
              const settings = getSettings();
              dispatch({
                type: 'SET_AUTHENTICATION',
                payload: _authentication.current,
              });
              if (!isAuth) {
                if (settings.use_msal_login) {
                  setLoading(true);
                  setTimeout(() => {
                    setLoading(false);
                  }, 2000);
                } else {
                  _authentication.current._xal
                    .getRedirectUri()
                    .then(redirectObj => {
                      setLoading(false);
                      console.log('xstreamingLog Redirect:', redirectObj);
                      _redirect.current = redirectObj;
                      dispatch({
                        type: 'SET_REDIRECT',
                        payload: redirectObj,
                      });
                    })
                    .catch(e => {
                      setLoading(false);
                    });
                }
              }
            })
            .catch(e => {
              setLoading(false);
              Alert.alert(t('Error'), e);
            });
        }
      }
    }

    return () => {
      subscription?.remove();
      // unsubscribe();
    };
  }, [
    t,
    route.params?.xalUrl,
    route.params?.msalLoginSuccess,
    route.params?.needRefresh,
    dispatch,
    navigation,
    isConnected,
  ]);

  const handleStartStream = async sessionId => {
    const settings = getSettings();
    const routeName =
      settings.native_touch || settings.render_engine !== 'web'
        ? 'NativeStream'
        : 'Stream';
    navigation.navigate({
      name: routeName,
      params: {
        sessionId,
        settings,
      },
    });
  };

  const renderContent = () => {
    // if (loading) {
    //   return null;
    // }
    return (
      <SafeAreaView style={styles.container}>
        <ScrollView>
          <View style={[styles.blockTitle]}>
            <Text variant="titleLarge" style={styles.blockTitleText}>
              XStreaming
            </Text>
          </View>

          {consoles.length > 0 ? (
            <View style={styles.consoleList}>
              <FlatList
                data={consoles}
                numColumns={numColumns}
                key={numColumns}
                contentContainerStyle={styles.listContainer}
                scrollEnabled={false}
                renderItem={({item}) => {
                  return (
                    <View
                      style={[
                        styles.consoleItem,
                        numColumns === 4 ? styles.listItemH : styles.listItemV,
                      ]}>
                      <ConsoleItem
                        consoleItem={item}
                        onPress={() => handleStartStream(item.serverId)}
                      />
                    </View>
                  );
                }}
              />
            </View>
          ) : (
            <View style={styles.noConsoles}>
              <Text variant="titleMedium">{t('NoConsoles')}</Text>
            </View>
          )}

          <View style={styles.blockTitle}>
            <Text variant="titleLarge" style={styles.blockTitleText}>
              {t('More')}
            </Text>
          </View>

          <View style={styles.moreItems}>
            {isLogined && streamingTokens && streamingTokens.xCloudToken && (
              <View
                style={[
                  styles.moreItem,
                  {width: width > 600 ? '15%' : width / 2 - 40},
                ]}>
                <HomeItem
                  title={t('Xcloud')}
                  iconNode={<CloudIcon color={'#FFB900'} />}
                  color={'#FFB900'}
                  onPress={() => navigation.navigate('Cloud')}
                />
              </View>
            )}

            <View
              style={[
                styles.moreItem,
                {width: width > 600 ? '15%' : width / 2 - 40},
              ]}>
              <HomeItem
                title={t('Settings')}
                iconNode={<SettingsIcon color={'#0078D7'} />}
                color={'#0078D7'}
                onPress={() => navigation.navigate('Settings')}
              />
            </View>
          </View>
        </ScrollView>
      </SafeAreaView>
    );
  };

  return (
    <>
      <Spinner loading={loading} text={loadingText} />

      {renderContent()}
    </>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    paddingTop: 40,
    marginTop: 40,
  },
  centerContainer: {
    flex: 1,
    justifyContent: 'center',
    alignItems: 'center',
    padding: 20,
  },
  title: {
    fontSize: 20,
    marginBottom: 10,
    textAlign: 'center',
  },
  spinnerTextStyle: {
    color: '#107C10',
    textAlign: 'center',
  },
  menuWrap: {
    width: 250,
  },
  noConsoles: {
    paddingLeft: 20,
    paddingRight: 20,
    paddingBottom: 20,
  },
  consoleList: {
    paddingLeft: 10,
    paddingRight: 10,
    paddingBottom: 10,
  },
  listContainer: {},
  consoleItem: {
    padding: 5,
  },
  listItemH: {
    width: '25%',
    justifyContent: 'center',
  },
  listItemV: {
    width: '50%',
    justifyContent: 'center',
  },
  blockTitle: {
    paddingLeft: 20,
    paddingRight: 10,
    paddingBottom: 10,
    marginBottom: 10,
  },
  blockTitleText: {
    paddingBottom: 3,
    borderBottomWidth: 1,
    borderColor: 'rgba(255, 255, 255, .1)',
  },
  moreItems: {
    paddingLeft: 20,
    paddingRight: 20,
    paddingBottom: 40,
    flexDirection: 'row',
    flexWrap: 'wrap',
    justifyContent: 'flex-start',
  },
  moreItem: {
    width: '15%',
    marginRight: 20,
    marginBottom: 10,
  },
});

export default HomeScreen;
