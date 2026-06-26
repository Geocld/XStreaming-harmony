import React from 'react';
import {StyleSheet, View} from 'react-native';
import {Text, Button} from 'react-native-paper';
import {useTranslation} from 'react-i18next';
import RNRestart from 'react-native-restart';
import LinkText from './LinkText';

type Props = {
  data: any;
};

const formatSeconds = (seconds: number) => {
  const m = Math.floor(seconds / 60);
  const s = seconds % 60;
  return `${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`;
};

const MsalAuth: React.FC<Props> = ({data}) => {
  const {t} = useTranslation();
  const [countdown, setCountdown] = React.useState(data?.expires_in ?? 0);
  const [msalBtnLoading, setMsalBtnLoading] = React.useState(false);

  React.useEffect(() => {
    if (countdown <= 0) {
      return;
    }

    const timer = setInterval(() => {
      setCountdown(prev => (prev > 0 ? prev - 1 : 0));
    }, 1000);

    return () => clearInterval(timer);
  }, [countdown]);

  if (!data) {
    return null;
  }

  return (
    <View style={styles.container}>
      <View style={[styles.mt10, styles.mb10]}>
        <LinkText url={data.verification_uri}>{data.verification_uri}</LinkText>
      </View>

      <Text variant="titleMedium" style={styles.center}>
        {t('MsalAuthTip')}
      </Text>

      {countdown > 0 && (
        <Text variant="titleLarge" style={[styles.center, styles.code]}>
          {data.user_code}
        </Text>
      )}

      {countdown > 0 ? (
        <View>
          <Text variant="labelSmall" style={styles.center}>
            {formatSeconds(countdown)}
          </Text>
          <Button
            style={styles.mt10}
            mode="outlined"
            loading={msalBtnLoading}
            onPress={() => setMsalBtnLoading(true)}>
            &nbsp;{t('Completed')}&nbsp;
          </Button>
        </View>
      ) : (
        <View>
          <Text variant="labelSmall" style={styles.red}>
            {t('MsalAuthTimeout')}
          </Text>
          <Button
            style={styles.mt10}
            mode="text"
            onPress={() => RNRestart.restart()}>
            &nbsp;{t('Refresh')}&nbsp;
          </Button>
        </View>
      )}
    </View>
  );
};

const styles = StyleSheet.create({
  container: {
    flex: 1,
    flexDirection: 'column',
    justifyContent: 'center',
    alignItems: 'center',
  },
  center: {
    textAlign: 'center',
  },
  code: {
    marginTop: 10,
    marginBottom: 10,
  },
  red: {
    color: 'red',
  },
  mt10: {
    marginTop: 10,
  },
  mb10: {
    marginBottom: 10,
  },
});

export default MsalAuth;
