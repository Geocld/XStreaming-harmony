import i18next from '../../i18n';

const {t} = i18next;

const gamepad = [
  // {
  //   name: 'maping',
  //   type: '',
  //   title: t('Key mapping'),
  //   description: t('Mapping key of gamepad'),
  //   data: [],
  // },
  // {
  //   name: 'gamepad_kernal',
  //   type: 'radio',
  //   title: t('Gamepad kernal'),
  //   description: t(
  //     'Select gamepad kernal, you can not use virtual gamepad in Web kernal',
  //   ),
  //   data: [
  //     {value: 'Native', text: 'Native'},
  //     {value: 'Web', text: 'Web'},
  //   ],
  // },
  {
    name: 'polling_rate',
    type: 'radio',
    title: t('Polling rate'),
    description: t('Modify controller response rate'),
    data: [
      {value: 250, text: '250HZ'},
      {value: 83.33, text: '83.33HZ'},
      {value: 62.5, text: '62.5HZ'},
      {value: 50, text: '50HZ'},
      {value: 41.67, text: '41.67HZ'},
      {value: 35.71, text: '35.71HZ'},
      {value: 31.25, text: '31.25HZ'},
      {value: 27.78, text: '27.78HZ'},
      {value: 25, text: '25HZ'},
      {value: 22.73, text: '22.73HZ'},
      {value: 20.83, text: '20.83HZ'},
      {value: 19.23, text: '19.23HZ'},
      {value: 17.86, text: '17.86HZ'},
      {value: 16.67, text: '16.67HZ'},
    ],
  },
  {
    name: 'vibration',
    type: 'radio',
    title: t('Vibration'),
    description: t(
      'If your controller supports vibration, you can set whether it vibrates during the game',
    ),
    data: [
      {value: true, text: t('Enable')},
      {value: false, text: t('Disable')},
    ],
  },
  {
    name: 'vibration_mode',
    type: 'radio',
    title: t('Vibration mode'),
    description: '设置震动模式(机身震动/控制器震动)',
    data: [
      {value: 'Device', text: '设备'},
      {value: 'Native', text: '控制器(仅使用USB驱动时生效)'},
    ],
  },
  {
    name: 'bind_usb_device',
    type: 'radio',
    title: 'USB驱动',
    description: '对xInput协议控制器使用内置的USB驱动',
    data: [
      {value: false, text: t('Disable')},
      {value: true, text: t('Enable')},
    ],
  },
  {
    name: 'rumble_intensity',
    type: 'radio',
    title: t('Vibration intensity'),
    description: t('Config vibration intensity of controller'),
    data: [
      {value: 1, text: t('VeryWeak')},
      {value: 2, text: t('Weak')},
      {value: 3, text: t('Normal')},
      {value: 4, text: t('Strong')},
      {value: 5, text: t('VeryStrong')},
    ],
  },
  {
    name: 'dead_zone',
    type: 'slider',
    min: 0.1,
    max: 0.9,
    step: 0.01,
    title: t('Joystick dead zone'),
    description: t('Config joystick dead zone'),
    data: [],
  },
  {
    name: 'edge_compensation',
    type: 'slider',
    min: 0,
    max: 20,
    step: 1,
    title: t('Joystick edge compensation'),
    description: t(
      "If your joystick's maximum value doesn't reach the expected level, you can set maximum value compensation",
    ),
    data: [],
  },
];

export default gamepad;
