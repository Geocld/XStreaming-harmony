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
import {Colors} from 'react-native/Libraries/NewAppScreen';
import {Button, Text} from 'react-native-paper';
import Spinner from '../components/Spinner';
import {useIsFocused} from '@react-navigation/native';
import ConsoleItem from '../components/ConsoleItem';
import HomeItem from '../components/HomeItem';

import {useSelector, useDispatch} from 'react-redux';
import {useTranslation} from 'react-i18next';
import {getSettings, saveSettings} from '../store/settingStore';
import Authentication from '../Authentication';
import WebApi from '../web';
import XcloudApi from '../xCloud';
import {
  saveConsolesData,
  getConsolesData,
  isConsolesDataValid,
} from '../store/consolesStore';

import {debugFactory} from '../utils/debug';

const log = debugFactory('HomeScreen');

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
  const [showLogin, setShowLogin] = React.useState(false);

  const authentication = useSelector(state => state.authentication);
  const _authentication = React.useRef(authentication);

  const redirect = useSelector(state => state.redirect);
  const _redirect = React.useRef(redirect);

  const isLogined = useSelector(state => state.isLogined);
  const _isLogined = React.useRef(isLogined);

  const webToken = useSelector(state => state.webToken);
  const webTokenRef = React.useRef(null);

  const _xHomeApiRef = React.useRef(null);

  const dispatch = useDispatch();

  const isFocused = useIsFocused();
  const _isFocused = React.useRef(isFocused);

  const {width} = Dimensions.get('window');

  React.useEffect(() => {
    console.log('xstreaming Page loaded.');
    // SplashScreen.hide();

    const updateLayout = () => {
      const {width: w, height: h} = Dimensions.get('window');
      setNumColumns(w > h ? 4 : 2);
    };

    updateLayout();
    const subscription = Dimensions.addEventListener('change', updateLayout);

    // const unsubscribe = NetInfo.addEventListener(state => {
    //   setIsConnected(state.isConnected);
    // });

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
        console.log('xstreaming Authentication initial.');

        // Auth completed callback
        const authenticationCompleted = async (_streamingTokens, _webToken) => {
          console.log('xstreaming Authentication completed');
          webTokenRef.current = _webToken;
          // console.log('xstreaming AuthenticationCompleted streamingTokens:', streamingTokens);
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
          setShowLogin(false);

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

            if (
              cacheData &&
              isConsolesDataValid(cacheData) &&
              cacheData.consoles
            ) {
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

        _authentication.current = new Authentication(
          authenticationCompleted,
          authenticationFailed,
        );
        dispatch({
          type: 'SET_AUTHENTICATION',
          payload: _authentication.current,
        });
      }

      if (_isFocused.current) {
        console.log('xstreaming HomeScreen isFocused:', _isFocused.current);

        // Return from Login screen
        if (route.params?.xalUrl) {
          if (!_isLogined.current) {
            console.log(
              'xstreaming HomeScreen receive xalUrl:',
              route.params?.xalUrl,
            );
            setXalUrl(route.params.xalUrl);
            setLoading(true);
            setLoadingText(
              t('Login successful, refreshing login credentials...'),
            );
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
              dispatch({
                type: 'SET_AUTHENTICATION',
                payload: _authentication.current,
              });
              if (!isAuth) {
                _authentication.current._xal
                  .getRedirectUri()
                  .then(redirectObj => {
                    setLoading(false);
                    console.log('xstreaming Redirect:', redirectObj);
                    _redirect.current = redirectObj;
                    dispatch({
                      type: 'SET_REDIRECT',
                      payload: redirectObj,
                    });
                    setShowLogin(true);
                  });
              }
            })
            .catch(e => {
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
    route.params?.needRefresh,
    dispatch,
    navigation,
    isConnected,
  ]);

  const handleLogin = () => {
    navigation.navigate('Login', {
      authUrl: _redirect.current.sisuAuth.MsaOauthRedirect,
    });
  };

  const handleStartStream = async sessionId => {
    const settings = getSettings();
    navigation.navigate({
      name: 'Stream',
      params: {
        sessionId,
        settings,
      },
    });
  };

  const renderLogin = () => {
    return (
      <View>
        <Text style={styles.title}>{t('NoLogin')}</Text>
        <Button mode="outlined" onPress={handleLogin}>
          &nbsp;{t('Login')}&nbsp;
        </Button>
      </View>
    );
  };

  const renderContent = () => {
    if (loading) {
      return null;
    }
    if (showLogin) {
      return <View style={styles.centerContainer}>{renderLogin()}</View>;
    } else {
      return (
        <SafeAreaView style={styles.container}>
          <ScrollView>
            <View style={[styles.blockTitle]}>
              <Text variant="titleLarge" style={styles.blockTitleText}>
                {t('Consoles')}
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
                          numColumns === 4
                            ? styles.listItemH
                            : styles.listItemV,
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
              <View
                style={[
                  styles.moreItem,
                  {width: width > 600 ? '15%' : width / 2 - 40},
                ]}>
                <HomeItem
                  title={t('Xcloud')}
                  icon={'google-controller'}
                  color={'#FFB900'}
                  onPress={() => navigation.navigate('Cloud')}
                />
              </View>

              {/* <View
                style={[
                  styles.moreItem,
                  {width: width > 600 ? '15%' : width / 2 - 40},
                ]}>
                <HomeItem
                  title={t('Achivements')}
                  icon={'trophy'}
                  color={'#E81123'}
                  onPress={() => navigation.navigate('Achivements')}
                />
              </View> */}

              <View
                style={[
                  styles.moreItem,
                  {width: width > 600 ? '15%' : width / 2 - 40},
                ]}>
                <HomeItem
                  title={t('Settings')}
                  icon={'cog-outline'}
                  color={'#0078D7'}
                  onPress={() => navigation.navigate('Settings')}
                />
              </View>
            </View>
          </ScrollView>
        </SafeAreaView>
      );
    }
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
    padding: 10,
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
