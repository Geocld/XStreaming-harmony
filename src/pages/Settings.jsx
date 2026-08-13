import React from 'react';
import {StyleSheet, ScrollView, Alert, View} from 'react-native';
import {Text} from 'react-native-paper';
import axios from 'axios';
import semver from 'semver';
import Spinner from '../components/Spinner';
import {resetSettings} from '../store/settingStore';
import SettingItem from '../components/SettingItem';
import {useSelector} from 'react-redux';
import RNRestart from 'react-native-restart';
import CookieManager from '@react-native-cookies/cookies';
import {useTranslation} from 'react-i18next';
import {debugFactory} from '../utils/debug';
import {clearStreamToken} from '../store/streamTokenStore';
import {clearWebToken} from '../store/webTokenStore';
import {clearXcloudData} from '../store/xcloudStore';
import {clearConsolesData} from '../store/consolesStore';
import {clearServerData} from '../store/serverStore';
import LinkText from '../components/LinkText';
import {getSettings} from '../store/settingStore';

import bases from '../common/settings/bases';
import display from '../common/settings/display';
import gamepad from '../common/settings/gamepad';
import audio from '../common/settings/audio';
import vgamepad from '../common/settings/vgamepad';
import sensor from '../common/settings/sensor';
import xhome from '../common/settings/xhome';
import xcloud from '../common/settings/xcloud';
import server from '../common/settings/server';
import others from '../common/settings/others';
import pkg from '../../package.json';

const log = debugFactory('SettingsScreen');

function SettingsScreen({navigation}) {
  const {t} = useTranslation();
  const authentication = useSelector(state => state.authentication);

  const isLogined = useSelector(state => state.isLogined);
  const redirect = useSelector(state => state.redirect);

  // const webToken = useSelector(state => state.webToken);
  // const reviewData = useSelector(state => state.reviewData);

  const [loading, setLoading] = React.useState(false);
  const [review, setReview] = React.useState(true);

  let sisuToken = null;
  let userToken = null;
  if (authentication) {
    authentication._tokenStore.load();
    sisuToken = authentication._tokenStore.getSisuToken();
    userToken = authentication._tokenStore.getUserToken();
  }

  let isAuthed = false;
  let user = '';

  if (sisuToken && sisuToken.data && sisuToken.data.AuthorizationToken) {
    isAuthed = true;

    if (sisuToken.data.AuthorizationToken.DisplayClaims) {
      try {
        user = sisuToken.data.AuthorizationToken.DisplayClaims.xui[0].mgt;
      } catch (e) {}
    }
  } else if (userToken && userToken.data) {
    isAuthed = true;
    user = userToken.data.user_id || userToken.data.email || '';
  }

  React.useEffect(() => {
    log.info('settings page show');
    axios
      .get('http://47.101.172.91:3000/api/getVersions', {
        timeout: 15 * 1000,
      })
      .then(res => {
        console.log('xstreamingLog review data:', res.data);
        if (res.status === 200) {
          const {latest} = res.data;
          const currentVersion = pkg.version;
          // 当前版本大于记录的release版本，就是处于审核的版本
          console.log('xstreamingLog version compare:', currentVersion, latest);
          if (semver.gt(currentVersion, latest)) {
            console.log('xstreamingLog is in review period');
            setReview(true);
          } else {
            setReview(false);
          }
        } else {
          setReview(false);
        }
      })
      .catch(e => {
        setReview(false);
      });
  }, []);

  const handleItemPress = async id => {
    if (id === 'logout') {
      Alert.alert(t('Warning'), t('Do you want to logout?'), [
        {
          text: t('Cancel'),
          style: 'cancel',
        },
        {
          text: t('Confirm'),
          style: 'default',
          onPress: () => {
            setLoading(true);
            clearStreamToken();
            clearWebToken();
            clearXcloudData();
            clearConsolesData();
            clearServerData();
            authentication._tokenStore.clear();
            CookieManager.clearAll();
            setTimeout(() => {
              RNRestart.restart();
            }, 1000);
          },
        },
      ]);
    } else if (id === 'debug') {
      navigation.navigate('Debug');
    } else {
      navigation.navigate('SettingDetail', {
        id,
      });
    }
  };

  const handleShowLogin = () => {
    const settings = getSettings();
    // console.log('xstreamingLog settings:', settings);
    if (review && settings.xhome_bitrate !== 33) {
      return false;
    }

    return true;
  };

  const handleClearCache = () => {
    clearXcloudData();
    clearConsolesData();
    clearServerData();
    resetSettings();
    setTimeout(() => {
      RNRestart.restart();
    }, 500);
  };

  const handleLogin = () => {
    const settings = getSettings();
    if (settings.use_msal_login) {
      navigation.navigate('MsalLogin');
      return;
    }

    if (redirect && redirect.sisuAuth) {
      navigation.navigate('Login', {
        authUrl: redirect.sisuAuth.MsaOauthRedirect,
      });
    } else {
      Alert.alert(
        t('Warning'),
        'SisuToken从微软服务器获取失败，请检查网络并重启应用，或切换到授权码关联。',
        [
          {
            text: '重启应用',
            style: 'default',
            onPress: () => {
              RNRestart.restart();
            },
          },
        ],
      );
    }
  };

  return (
    <View style={styles.container}>
      <Spinner loading={loading} text={t('Loading...')} />

      <ScrollView>
        <View>
          <View style={styles.contentTitle}>
            <Text variant="titleLarge" style={styles.titleText}>
              {t('BasesSettings')}
            </Text>
          </View>

          {bases.map((meta, idx) => {
            return (
              <SettingItem
                key={meta.name || idx}
                title={meta.title}
                description={meta.description}
                onPress={() => handleItemPress(meta.name)}
              />
            );
          })}
        </View>

        <View>
          <View style={styles.contentTitle}>
            <Text variant="titleLarge" style={styles.titleText}>
              {t('DisplaySettings')}
            </Text>
          </View>

          {display.map((meta, idx) => {
            return (
              <SettingItem
                key={meta.name || idx}
                title={meta.title}
                description={meta.description}
                onPress={() => handleItemPress(meta.name)}
              />
            );
          })}
        </View>

        <View>
          <View style={styles.contentTitle}>
            <Text variant="titleLarge" style={styles.titleText}>
              {t('GamepadSettings')}
            </Text>
          </View>

          {gamepad.map((meta, idx) => {
            return (
              <SettingItem
                key={meta.name || idx}
                title={meta.title}
                description={meta.description}
                onPress={() => handleItemPress(meta.name)}
              />
            );
          })}

          {vgamepad.map((meta, idx) => {
            return (
              <SettingItem
                key={meta.name || idx}
                title={meta.title}
                description={meta.description}
                onPress={() => handleItemPress(meta.name)}
              />
            );
          })}

          {/* <SettingItem
            title={t('Customize virtual buttons')}
            description={t('Customize buttons of virtual controller')}
            onPress={() => {
              navigation.navigate('VirtualGamepadSettings');
            }}
          /> */}
        </View>

        <View>
          <View style={styles.contentTitle}>
            <Text variant="titleLarge" style={styles.titleText}>
              {t('SensorSettings')}
            </Text>
          </View>

          {sensor.map((meta, idx) => {
            return (
              <SettingItem
                key={meta.name || idx}
                title={meta.title}
                description={meta.description}
                onPress={() => handleItemPress(meta.name)}
              />
            );
          })}
        </View>

        <View>
          <View style={styles.contentTitle}>
            <Text variant="titleLarge" style={styles.titleText}>
              {t('AudioSettings')}
            </Text>
          </View>

          {audio.map((meta, idx) => {
            return (
              <SettingItem
                key={meta.name || idx}
                title={meta.title}
                description={meta.description}
                onPress={() => handleItemPress(meta.name)}
              />
            );
          })}
        </View>

        {isLogined && (
          <View>
            <View style={styles.contentTitle}>
              <Text variant="titleLarge" style={styles.titleText}>
                {t('XcloudSettings')}
              </Text>
            </View>

            {xcloud.map((meta, idx) => {
              return (
                <SettingItem
                  key={meta.name || idx}
                  title={meta.title}
                  description={meta.description}
                  onPress={() => handleItemPress(meta.name)}
                />
              );
            })}
          </View>
        )}

        {isLogined && (
          <View>
            <View style={styles.contentTitle}>
              <Text variant="titleLarge" style={styles.titleText}>
                {t('XchomeSettings')}
              </Text>
            </View>

            {xhome.map((meta, idx) => {
              return (
                <SettingItem
                  key={meta.name || idx}
                  title={meta.title}
                  description={meta.description}
                  onPress={() => handleItemPress(meta.name)}
                />
              );
            })}
          </View>
        )}

        <View>
          <View style={styles.contentTitle}>
            <Text variant="titleLarge" style={styles.titleText}>
              {t('TurnServerSettings')}
            </Text>
          </View>

          {server.map((meta, idx) => {
            return (
              <SettingItem
                key={meta.name || idx}
                title={meta.title}
                description={meta.description}
                onPress={() => handleItemPress(meta.name)}
              />
            );
          })}
          <SettingItem
            title={t('TURN server')}
            description={t('Custom TURN server')}
            onPress={() => navigation.navigate('Server')}
          />
        </View>

        <View>
          <View style={styles.contentTitle}>
            <Text variant="titleLarge" style={styles.titleText}>
              {t('Others')}
            </Text>
          </View>

          {others.map((meta, idx) => {
            return (
              <SettingItem
                key={meta.name || idx}
                title={meta.title}
                description={meta.description}
                onPress={() => handleItemPress(meta.name)}
              />
            );
          })}

          <SettingItem
            title={t('Clear Cache')}
            description={t('Clear XStreaming Cache Data(Keep login data)')}
            onPress={() => handleClearCache()}
          />

          <SettingItem
            title={'关于'}
            description={''}
            onPress={() => {
              navigation.navigate('About');
            }}
          />

          {handleShowLogin() && !isAuthed && (
            <SettingItem
              title={'关联微软账号'}
              description={''}
              onPress={() => handleLogin()}
            />
          )}

          {isAuthed ? (
            <SettingItem
              title={t('Logout')}
              description={user ? `${t('Current user')}: ${user}` : ''}
              onPress={() => handleItemPress('logout')}
            />
          ) : null}

          {__DEV__ && (
            <SettingItem
              title={'DEBUG'}
              description={'Enter debug'}
              onPress={() => handleItemPress('debug')}
            />
          )}
        </View>

        <View
          // eslint-disable-next-line react-native/no-inline-styles
          style={{
            justifyContent: 'center',
            alignItems: 'center',
            marginTop: 20,
            marginBottom: 20,
          }}>
          <LinkText
            url={'https://beian.miit.gov.cn/#/Integrated/index'}
            // eslint-disable-next-line react-native/no-inline-styles
            style={{color: '#eee'}}>
            粤ICP备2025410095号-2A
          </LinkText>
        </View>
      </ScrollView>
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
  },
  backdrop: {
    backgroundColor: 'rgba(0, 0, 0, 0.5)',
  },
  contentTitle: {
    padding: 15,
    paddingBottom: 0,
  },
  titleText: {
    color: '#107C10',
  },
  version: {
    paddingTop: 20,
    paddingBottom: 50,
    textAlign: 'center',
  },
});

export default SettingsScreen;
