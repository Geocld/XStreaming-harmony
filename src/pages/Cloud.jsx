import React from 'react';
import {
  StyleSheet,
  View,
  FlatList,
  Dimensions,
  ActivityIndicator,
  TouchableOpacity,
} from 'react-native';
import {Text, SegmentedButtons, Appbar, Chip} from 'react-native-paper';
import Svg, {Circle, Path} from 'react-native-svg';
import Spinner from '../components/Spinner';
import {useSelector, useDispatch} from 'react-redux';
import TitleItem from '../components/TitleItem';
import XcloudApi from '../xCloud';
import Empty from '../components/Empty';
// import mockData from '../mock/data';
import {useTranslation} from 'react-i18next';
import {
  getXcloudData,
  saveXcloudData,
  isxCloudDataValid,
} from '../store/xcloudStore';

const SearchIcon = ({color = '#107C10', size = 24}) => (
  <Svg width={size} height={size} viewBox="0 0 24 24">
    <Circle
      cx={10.5}
      cy={10.5}
      r={6.5}
      stroke={color}
      strokeWidth={2}
      fill="none"
    />
    <Path
      d="M15.3 15.3L21 21"
      stroke={color}
      strokeWidth={2}
      strokeLinecap="round"
      fill="none"
    />
  </Svg>
);

function CloudScreen({navigation, route}) {
  const {t, i18n} = useTranslation();
  const dispatch = useDispatch();
  const streamingTokens = useSelector(state => state.streamingTokens);
  const starTitles = useSelector(state => state.stars || []);

  const currentLanguage = i18n.language;

  // log.info('streamingTokens:', streamingTokens);

  const [current, setCurrent] = React.useState(0);
  const [numColumns, setNumColumns] = React.useState(2);
  const [currentPage, setCurrentPage] = React.useState(1);

  const [loading, setLoading] = React.useState(false);
  const [loadmoring, setLoadmoring] = React.useState(false);
  const [isLimited, setIsLimited] = React.useState(false);
  const [showToturial, setShowToturial] = React.useState(false);
  const [titles, setTitles] = React.useState([]);
  const [newTitles, setNewTitles] = React.useState([]);
  const [titlesMap, setTitlesMap] = React.useState({});
  const [recentTitles, setRecentTitles] = React.useState([]);
  const [orgTitles, setOrgTitles] = React.useState([]);
  const [keyword, setKeyword] = React.useState('');
  const flatListRef = React.useRef(null);
  const isFetchGame = React.useRef(false);

  const currentTitles = React.useRef([]);
  const totalPage = React.useRef(0);

  React.useEffect(() => {
    if (route.params?.keyword) {
      setKeyword(route.params.keyword);
    }
    if (!streamingTokens.xCloudToken) {
      setIsLimited(true);
    }
    const fetchGames = (silent = false) => {
      if (silent) {
        console.log('xstreaming Fetch games silent');
      }
      if (streamingTokens.xCloudToken) {
        const _xCloudApi = new XcloudApi(
          streamingTokens.xCloudToken.getDefaultRegion().baseUri,
          streamingTokens.xCloudToken.data.gsToken,
          'cloud',
        );

        !silent && setLoading(true);
        _xCloudApi.getTitles().then(res => {
          // log.info('_xCloudApi.getTitles res: ', titles);
          if (res.results) {
            _xCloudApi.getGamePassProducts(res.results).then(_titles => {
              setTitles(_titles);

              const _titleMap = {};

              _titles.forEach(item => {
                _titleMap[item.productId] = item;
              });

              setTitlesMap(_titleMap);

              // Get new games
              _xCloudApi.getNewTitles().then(newTitleRes => {
                const _newTitles = [];
                newTitleRes.forEach(item => {
                  if (
                    item.id &&
                    _titleMap[item.id] &&
                    (_titleMap[item.id].titleId ||
                      _titleMap[item.id].XCloudTitleId)
                  ) {
                    _newTitles.push(_titleMap[item.id]);
                  }
                });
                setNewTitles(_newTitles);

                // Get recent games
                _xCloudApi.getRecentTitles().then(recentTitleRes => {
                  const results = recentTitleRes.results || [];
                  const _recentTitles = [];
                  results.forEach(item => {
                    if (item.details && item.details.productId) {
                      const productId = item.details.productId;
                      const productIdUp = productId.toUpperCase();
                      if (_titleMap[productId] || _titleMap[productIdUp]) {
                        _recentTitles.push(
                          _titleMap[productId] || _titleMap[productIdUp],
                        );
                      }
                    }
                  });
                  setRecentTitles(_recentTitles);
                  setLoading(false);
                  isFetchGame.current = true;

                  // update cache
                  const cacheData = getXcloudData();
                  saveXcloudData({
                    ...cacheData,
                    titles: _titles,
                    titleMap: _titleMap,
                    newTitles: _newTitles,
                    recentTitles: _recentTitles,
                  });
                });
              });
            });
          }
        });
      }
    };
    if (!isFetchGame.current) {
      // Get xcloud data from cache
      const cacheData = getXcloudData();
      if (cacheData && isxCloudDataValid(cacheData)) {
        console.log('xstreaming Get xcloud data from cache');
        let {
          titles: _titles,
          titleMap: _titleMap,
          newTitles: _newTitles,
          starTitles: _starTitles,
          recentTitles: _recentTitles,
        } = cacheData;

        // Filter duplicate titles

        setTitles(_titles);
        setTitlesMap(_titleMap);
        setNewTitles(_newTitles);
        setRecentTitles(_recentTitles);

        dispatch({
          type: 'SET_STARS',
          payload: _starTitles,
        });

        // Update silent
        fetchGames(true);
      } else {
        fetchGames();
      }
    }

    const updateLayout = () => {
      const {width} = Dimensions.get('window');
      if (width < 800) {
        setNumColumns(2);
      } else if (width >= 800 && width < 1500) {
        setNumColumns(4);
      } else if (width >= 1500) {
        setNumColumns(8);
      }
    };

    updateLayout();
    const subscription = Dimensions.addEventListener('change', updateLayout);

    return () => {
      subscription?.remove();
    };
  }, [
    route.params?.keyword,
    streamingTokens.xCloudToken,
    navigation,
    dispatch,
  ]);

  const handleViewDetail = titleItem => {
    navigation.navigate('TitleDetail', {titleItem});
  };

  const scrollToTop = () => {
    flatListRef.current?.scrollToOffset({animated: true, offset: 0});
  };

  const loadMoreData = () => {
    if (currentPage <= totalPage.current) {
      setLoadmoring(true);
      setCurrentPage(currentPage + 1);
      setTimeout(() => {
        setLoadmoring(false);
      }, 1500);
    } else {
      setLoadmoring(false);
    }
  };

  const footLoading = () => {
    if (loadmoring) {
      return (
        <ActivityIndicator
          size="large"
          color="#0000ff"
          style={styles.loadingIndicator}
        />
      );
    } else {
      return null;
    }
  };

  const handleSelectCategories = val => {
    setCurrent(val);
    setLoading(true);
    setCurrentPage(1);
    scrollToTop();
    setTimeout(() => {
      setLoading(false);
    }, 1000);
  };

  /**
   * 0 - recent
   * 1 - star
   * 2 - newest
   * 3 - all
   */
  switch (current) {
    case 0:
      currentTitles.current = recentTitles;
      break;
    case 1:
      const _starTitles = [];
      titles.forEach(item => {
        // Get star games
        if (
          starTitles.includes(item.XCloudTitleId) ||
          starTitles.includes(item.titleId)
        ) {
          _starTitles.push(item);
        }
      });
      currentTitles.current = _starTitles;
      break;
    case 2:
      currentTitles.current = newTitles;
      break;
    case 3:
      currentTitles.current = titles;
      break;
    default:
      currentTitles.current = [];
      break;
  }

  if (keyword.length > 0) {
    currentTitles.current = currentTitles.current.filter(title => {
      return (
        title.ProductTitle.toUpperCase().indexOf(keyword.toUpperCase()) > -1
      );
    });
  }

  if (currentTitles.current.length > 0) {
    totalPage.current = Math.ceil(currentTitles.current.length / 20);
  }

  // Show 20 titles per page
  const endIdx = currentPage * 20;
  let showTitles = currentTitles.current.slice(0, endIdx);

  return (
    <>
      <Spinner loading={loading} text={t('Loading...')} />

      {!isLimited && (
        <>
          <View style={styles.gameContainer}>
            <Appbar.Header statusBarHeight={0}>
              <Appbar.Content
                title={
                  <SegmentedButtons
                    value={current}
                    onValueChange={handleSelectCategories}
                    style={{marginRight: 10}}
                    buttons={[
                      {
                        value: 0,
                        label: t('Recently'),
                      },
                      {
                        value: 1,
                        label: t('Stars'),
                      },
                      {
                        value: 2,
                        label: t('Newest'),
                      },
                      {value: 3, label: t('All')},
                    ]}
                  />
                }
              />
              <TouchableOpacity
                activeOpacity={0.6}
                accessibilityRole="button"
                accessibilityLabel={t('Search')}
                style={styles.searchAction}
                onPress={() => {
                  navigation.navigate('Search', {
                    keyword,
                  });
                }}>
                <SearchIcon />
              </TouchableOpacity>
            </Appbar.Header>

            {keyword && (
              <View style={styles.search}>
                <Chip onClose={() => setKeyword('')}>{keyword}</Chip>
              </View>
            )}

            {!loading && !showTitles.length && <Empty />}

            {showTitles.length > 0 && (
              <>
                <FlatList
                  ref={flatListRef}
                  data={showTitles}
                  numColumns={numColumns}
                  key={numColumns}
                  contentContainerStyle={styles.listContainer}
                  renderItem={({item}) => {
                    return (
                      <View
                        style={
                          numColumns === 2 ? styles.listItemH : styles.listItemV
                        }>
                        <TitleItem
                          titleItem={item}
                          onPress={handleViewDetail}
                        />
                      </View>
                    );
                  }}
                  onEndReached={loadMoreData}
                  onEndReachedThreshold={0.1}
                  ListFooterComponent={footLoading}
                />
              </>
            )}
          </View>
        </>
      )}

      {isLimited && (
        <View style={styles.container}>
          <View>
            <Text style={styles.tips} category="s1">
              {t('NoXGP')}
            </Text>
          </View>
        </View>
      )}
    </>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    justifyContent: 'center',
    alignItems: 'center',
    padding: 20,
  },
  tips: {
    textAlign: 'center',
    lineHeight: 30,
  },
  gameContainer: {
    flex: 1,
  },
  categoryWrap: {
    width: 200,
    padding: 10,
  },
  listContainer: {},
  listItemH: {
    width: '50%',
    justifyContent: 'center',
  },
  listItemV: {
    width: '25%',
    justifyContent: 'center',
  },
  loadingIndicator: {
    padding: 20,
  },
  search: {
    paddingLeft: 10,
    paddingRight: 10,
  },
  searchAction: {
    width: 48,
    height: 48,
    alignItems: 'center',
    justifyContent: 'center',
  },
  tutorialText: {
    textAlign: 'center',
    paddingTop: 5,
    paddingBottom: 10,
  },
});

export default CloudScreen;
