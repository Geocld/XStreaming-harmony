import React from 'react';
import {Alert, StyleSheet, View} from 'react-native';
import {useTranslation} from 'react-i18next';
import Spinner from '../components/Spinner';
import MsalAuth from '../components/MsalAuth';
import Msal from '../xal/msal';
import TokenStore from '../xal/tokenstore';

function MsalLoginScreen({navigation}) {
  const {t} = useTranslation();
  const [loading, setLoading] = React.useState(true);
  const [msalData, setMsalData] = React.useState(null);

  React.useEffect(() => {
    let mounted = true;
    const tokenStore = new TokenStore();
    tokenStore.load();
    const msal = new Msal(tokenStore);

    msal
      .doDeviceCodeAuth()
      .then(data => {
        if (!mounted) {
          return;
        }
        setMsalData(data);
        setLoading(false);
        return msal.doPollForDeviceCodeAuth(data.device_code);
      })
      .then(result => {
        if (!mounted || !result) {
          return;
        }
        navigation.navigate({
          name: 'Home',
          params: {msalLoginSuccess: Date.now()},
          merge: true,
        });
      })
      .catch(e => {
        if (!mounted) {
          return;
        }
        setLoading(false);
        Alert.alert(t('Error'), 'MSAL device code error: ' + e);
      });

    return () => {
      mounted = false;
    };
  }, [navigation, t]);

  return (
    <View style={styles.container}>
      <Spinner loading={loading} text={t('Loading...')} />
      {msalData && <MsalAuth data={msalData} />}
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
  },
});

export default MsalLoginScreen;
