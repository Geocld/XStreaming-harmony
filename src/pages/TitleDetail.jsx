import React from 'react';
import {StyleSheet, View, ScrollView, Image} from 'react-native';
import {
  Text,
  Button,
  Portal,
  Modal,
  Card,
  HelperText,
} from 'react-native-paper';
import Spinner from '../components/Spinner';
import {useSelector} from 'react-redux';
import {getSettings} from '../store/settingStore';
import {useTranslation} from 'react-i18next';
import {debugFactory} from '../utils/debug';
import games from '../mock/games.json';

const log = debugFactory('TitleDetailScreen');

const warnTitles = ['MINECRAFTDUNGEONS', 'MICROSOFTFLIGHTSIMULATOR'];

function TitleDetail({navigation, route}) {
  const {t} = useTranslation();
  const [titleItem, setTitleItem] = React.useState(null);
  const [settings, setSettings] = React.useState({});
  const streamingTokens = useSelector(state => state.streamingTokens);
  const [showUsbWarnModal, setShowUsbWarnShowModal] = React.useState(false);

  React.useEffect(() => {
    log.info('TitleDetail titleItem:', route.params?.titleItem);
    if (route.params?.titleItem) {
      setTitleItem(route.params.titleItem);
    }
    const _settings = getSettings();
    setSettings(_settings);
    navigation.setOptions({
      title: route.params?.titleItem.ProductTitle || '',
    });
  }, [route.params?.titleItem, navigation]);

  const handleStartGame = async () => {
    const titleId = titleItem.titleId || titleItem.XCloudTitleId;
    console.log('xstreaming HandleStartCloudGame titleId:', titleId);
    handleNavigateStream();
  };

  const handleNavigateStream = () => {
    navigation.navigate({
      name: 'Stream',
      params: {
        sessionId: titleItem.titleId || titleItem.XCloudTitleId,
        settings,
        streamType: 'cloud',
      },
    });
  };

  let isByorg = false;
  if (
    titleItem &&
    !titleItem.XCloudTitleId &&
    titleItem.details &&
    titleItem.details.programs
  ) {
    if (titleItem.details.programs.indexOf('BYOG') > -1) {
      isByorg = true;
    }
  }

  let description = '';
  if (
    titleItem &&
    games[titleItem.XboxTitleId] &&
    games[titleItem.XboxTitleId].short_description
  ) {
    description = games[titleItem.XboxTitleId].short_description;
  }

  return (
    <View style={styles.container}>
      <Spinner loading={!titleItem} text={t('Loading...')} />

      {titleItem && (
        <>
          <ScrollView style={styles.scrollView}>
            {titleItem.Image_Poster && (
              <Image
                source={{
                  uri: 'https:' + titleItem.Image_Poster.URL,
                }}
                resizeMode="center"
                style={styles.image}
              />
            )}
            <View style={styles.textWrap}>
              <Text variant="titleLarge" style={styles.productTitle}>
                {titleItem.ProductTitle}
              </Text>
              <Text variant="titleMedium">{titleItem.PublisherName}</Text>
            </View>

            {isByorg && (
              <View style={styles.tagsWrap}>
                <HelperText type="error" visible={true}>
                  {t('byorg')}
                </HelperText>
              </View>
            )}

            {warnTitles.indexOf(titleItem.titleId) > -1 ? (
              <View style={styles.tagsWrap}>
                <HelperText type="error" visible={true}>
                  {t('compatibleWarn')}
                </HelperText>
              </View>
            ) : null}

            <View style={styles.tagsWrap}>
              {titleItem.LocalizedCategories.map(item => {
                return (
                  <View style={styles.tagContainer} key={item}>
                    <Text variant="titleSmall">{item}</Text>
                  </View>
                );
              })}
            </View>

            <View style={styles.description}>
              <Text variant="titleSmall">{description}</Text>
            </View>
          </ScrollView>

          <View style={styles.buttonWrap}>
            <Button
              mode="elevated"
              style={styles.button}
              onPress={handleStartGame}>
              &nbsp;{t('Start game')} &nbsp;
            </Button>
            <Button
              mode="text"
              style={styles.button}
              onPress={() => navigation.goBack()}>
              {t('Back')}
            </Button>
          </View>
        </>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
  },
  scrollView: {
    flex: 1,
    marginBottom: 120, // Adjust the marginBottom value to accommodate the button height
  },
  image: {
    width: '100%',
    height: 960 / 3,
  },
  textWrap: {
    padding: 10,
  },
  tagsWrap: {
    padding: 10,
    display: 'flex',
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
  },
  tagContainer: {
    borderColor: '#999999',
    borderWidth: 1,
    borderRadius: 5,
    padding: 5,
    marginRight: 5,
    marginBottom: 10,
  },
  description: {
    paddingLeft: 10,
    paddingRight: 10,
  },
  productTitle: {
    marginBottom: 10,
  },
  buttonWrap: {
    position: 'absolute',
    left: 0,
    width: '100%',
    bottom: 20,
    paddingLeft: 10,
    paddingRight: 10,
  },
  button: {
    marginTop: 10,
  },
});

export default TitleDetail;
