import React from 'react';
import {useColorScheme} from 'react-native';
import {
  PaperProvider,
  MD3DarkTheme,
  MD3LightTheme,
  adaptNavigationTheme,
} from 'react-native-paper';

import {createStackNavigator} from '@react-navigation/stack';
import {
  NavigationContainer,
  DarkTheme as NavigationDarkTheme,
  DefaultTheme as NavigationDefaultTheme,
} from '@react-navigation/native';

import merge from 'deepmerge';
import {Provider} from 'react-redux';
import store from './store';
import {getSettings} from './store/settingStore';
import {saveServerData} from './store/serverStore';
import customLightTheme from './theme/index';
import customDarkTheme from './theme/index.dark';

import HomeScreen from './pages/Home';
import LoginScreen from './pages/Login';
import MsalLoginScreen from './pages/MsalLogin';
import StreamScreen from './pages/Stream';
import NativeStreamScreen from './pages/NativeStream';
import SettingsScreen from './pages/Settings';
import SettingDetailScreen from './pages/SettingDetail';
import VirtualGamepadSettingsScreen from './pages/VirtualGamepadSettings';
import CustomGamepadScreen from './pages/CustomGamepad';
import CloudScreen from './pages/Cloud';
import TitleDetailScreen from './pages/TitleDetail';
import SearchScreen from './pages/Search';
import AboutScreen from './pages/About';
import DebugScreen from './pages/Debug';
import ServerScreen from './pages/Server';
import getServer from './utils/get-server';

// import {useTranslation} from 'react-i18next';

import './i18n';

const RootStack = createStackNavigator();

const {LightTheme, DarkTheme} = adaptNavigationTheme({
  reactNavigationLight: NavigationDefaultTheme,
  reactNavigationDark: NavigationDarkTheme,
});

const paperLightTheme = {
  ...MD3LightTheme,
  colors: customLightTheme.colors,
};

const paperDarkTheme = {
  ...MD3DarkTheme,
  colors: customDarkTheme.colors,
};

const CombinedDefaultTheme = merge(paperLightTheme, LightTheme);
const CombinedDarkTheme = merge(paperDarkTheme, DarkTheme);

function App() {
  const colorScheme = useColorScheme();
  const settings = getSettings();

  React.useEffect(() => {
    getServer().then((data: any) => {
      if (data && data.url && data.username && data.credential) {
        saveServerData(data);
      }
    });
  }, []);

  let paperTheme = paperDarkTheme;
  let navigationTheme = CombinedDarkTheme;

  if (settings.theme === 'auto') {
    paperTheme = colorScheme === 'dark' ? paperDarkTheme : paperLightTheme;
    navigationTheme =
      colorScheme === 'dark' ? CombinedDarkTheme : CombinedDefaultTheme;
  } else if (settings.theme === 'light') {
    paperTheme = paperLightTheme;
    navigationTheme = CombinedDefaultTheme;
  }

  return (
    <>
      <Provider store={store}>
        <PaperProvider theme={paperTheme}>
          <NavigationContainer theme={navigationTheme}>
            <RootStack.Navigator>
              <RootStack.Group>
                <RootStack.Screen
                  name="Home"
                  component={HomeScreen}
                  options={{headerShown: false}}
                />
                <RootStack.Screen
                  name="Login"
                  component={LoginScreen}
                  options={{title: '关联'}}
                />
                <RootStack.Screen
                  name="MsalLogin"
                  component={MsalLoginScreen}
                  options={{title: '授权码登录'}}
                />
                <RootStack.Screen
                  name="Cloud"
                  component={CloudScreen}
                  options={{title: '云串流'}}
                />
                <RootStack.Screen
                  name="Stream"
                  component={StreamScreen}
                  options={{headerShown: false}}
                />
                <RootStack.Screen
                  name="NativeStream"
                  component={NativeStreamScreen}
                  options={{headerShown: false}}
                />
                <RootStack.Screen
                  name="Search"
                  component={SearchScreen}
                  options={{title: '搜索'}}
                />
                <RootStack.Screen
                  name="Settings"
                  component={SettingsScreen}
                  options={{title: '设置'}}
                />
                <RootStack.Screen
                  name="Server"
                  component={ServerScreen}
                  options={{title: '服务器'}}
                />
                <RootStack.Screen
                  name="SettingDetail"
                  component={SettingDetailScreen}
                />
                <RootStack.Screen
                  name="VirtualGamepadSettings"
                  component={VirtualGamepadSettingsScreen}
                  options={{title: '自定义'}}
                />
                <RootStack.Screen
                  name="CustomGamepad"
                  component={CustomGamepadScreen}
                  options={{headerShown: false}}
                />
                <RootStack.Screen
                  name="About"
                  component={AboutScreen}
                  options={{title: '关于'}}
                />
                <RootStack.Screen
                  name="Debug"
                  component={DebugScreen}
                  options={{title: 'Debug'}}
                />
              </RootStack.Group>

              <RootStack.Group screenOptions={{presentation: 'modal'}}>
                <RootStack.Screen
                  name="TitleDetail"
                  component={TitleDetailScreen}
                />
              </RootStack.Group>
            </RootStack.Navigator>
          </NavigationContainer>
        </PaperProvider>
      </Provider>
    </>
  );
}

export default App;
