import i18next from '../../i18n';

const {t} = i18next;

const xcloud = [
  {
    name: 'force_region_ip',
    type: 'radio',
    title: t('Set region'),
    description: t(
      'Changing the region allows you to use XGPU services without a proxy',
    ),
    data: [
      {value: '', text: t('Default')},
      {value: '203.41.44.20', text: t('Australia')},
      {value: '200.221.11.101', text: t('Brazil1')},
      {value: '169.150.198.66', text: t('Brazil2')},
      {value: '194.25.0.68', text: t('Europe')},
      {value: '104.211.224.146', text: t('South India')},
      {value: '104.211.96.159', text: t('Central India')},
      {value: '138.199.21.239', text: t('Japan1')},
      {value: '210.131.113.123', text: t('Japan2')},
      {value: '168.126.63.1', text: t('Korea1')},
      {value: '121.125.60.151', text: t('Korea2')},
      {value: '4.2.2.2', text: t('United States1')},
      {value: '143.244.47.65', text: t('United States2')},
      {value: '45.134.212.66', text: t('Poland')},
    ],
  },
  {
    name: 'signaling_cloud',
    type: 'radio',
    title: t('Signal server') + '(xCloud)',
    description: t(
      'The signaling server is a server for stream negotiation. If the host cannot connect, please try modifying this option',
    ),
    data: [],
  },
  {
    name: 'preferred_game_language',
    type: 'radio',
    title: t('Preferred language of game'),
    description: t('Set language of cloud game'),
    data: [
      {value: '', text: 'Default'},
      {value: 'ar-SA', text: 'Arabic (Saudi Arabia)'},
      {value: 'cs-CZ', text: 'Czech'},
      {value: 'da-DK', text: 'Danish'},
      {value: 'de-DE', text: 'German'},
      {value: 'el-GR', text: 'Greek'},
      {value: 'en-GB', text: 'English (United Kingdom)'},
      {value: 'en-US', text: 'English (United States)'},
      {value: 'es-ES', text: 'Spanish (Spain)'},
      {value: 'es-MX', text: 'Spanish (Mexico)'},
      {value: 'fi-FI', text: 'Swedish'},
      {value: 'fr-FR', text: 'French'},
      {value: 'he-IL', text: 'Hebrew'},
      {value: 'hu-HU', text: 'Hungarian'},
      {value: 'it-IT', text: 'Italian'},
      {value: 'ja-JP', text: '日本語'},
      {value: 'ko-KR', text: 'Korean'},
      {value: 'nb-NO', text: 'Norwegian'},
      {value: 'nl-NL', text: 'Dutch'},
      {value: 'pl-PL', text: 'Polish'},
      {value: 'pt-BR', text: 'Portuguese (Brazil)'},
      {value: 'pt-PT', text: 'Portuguese (Portugal)'},
      {value: 'ru-RU', text: 'Russian'},
      {value: 'sk-SK', text: 'Slovak'},
      {value: 'sv-SE', text: 'Swedish'},
      {value: 'tr-TR', text: 'Turkish'},
      {value: 'zh-CN', text: '简体中文'},
      {value: 'zh-TW', text: '繁體中文'},
    ],
  },
];

export default xcloud;
