export namespace Limelight {

  export enum ButtonFlags {
    A         = 0x1000,
    B         = 0x2000,
    X         = 0x4000,
    Y         = 0x8000,
    Up        = 0x0001,
    Down      = 0x0002,
    Left      = 0x0004,
    Right     = 0x0008,
    LB        = 0x0100,
    RB        = 0x0200,
    Play      = 0x0010,
    Back      = 0x0020,
    LS        = 0x0040,
    RS        = 0x0080,
    Special   = 0x0400,
    Paddle1   = 0x010000,
    Paddle2   = 0x020000,
    Paddle3   = 0x040000,
    Paddle4   = 0x080000,
    Touchpad  = 0x100000,
    Mics      = 0x200000,
  }

  export enum ControllerTypes {
    Unknown   = 0x00,
    Xbox      = 0x01,
    PS        = 0x02,
    Nintendo  = 0x03,
  }

  export enum ControllerCapabilities {
    AnalogTriggers  = 0x01,
    Rumble          = 0x02,
    TriggerRumble   = 0x04,
    Touchpad        = 0x08,
    Accel           = 0x10,
    Gyro            = 0x20,
    BatteryState    = 0x40,
    RgbLed          = 0x80,
  }

}