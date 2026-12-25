export interface VoiceKeyGuideSection {
  heading: string;
  lines: string[];
}

export const VOICE_KEY_CONSOLE_URL: string = 'https://console.volcengine.com/speech/new/setting/apikeys';
export const VOICE_KEY_OFFICIAL_DOC_URL: string =
  'https://docs.volcengine.com/docs/doubao-voice/real-time-speech-recognition?lang=zh';

export const VOICE_KEY_GUIDE_INTRO: string =
  '虎码语音输入支持小艺（本地离线）与豆包（云端 API）两种引擎。小艺免 API Key 开箱即用；本指引仅适用于选择豆包引擎时，使用豆包流式语音识别模型 2.0（seed-asr-realtime-2.0），需在火山引擎开通服务并获取 API Key。';

export const VOICE_KEY_GUIDE_SECTIONS: VoiceKeyGuideSection[] = [
  {
    heading: '1. 开通语音识别服务',
    lines: [
      '登录火山引擎控制台，进入「豆包语音」，选择准备使用的项目。',
      '打开「开发者 > 开通管理」，确认已开通「豆包流式语音识别模型 2.0」。开通和调用可能产生费用，请先核对控制台的计费说明。'
    ]
  },
  {
    heading: '2. 创建并复制 API Key',
    lines: [
      '在新版豆包语音控制台打开「开发者 > API Key」，点击「创建API Key」。',
      '确认所属项目，给 Key 起一个便于识别的名称，创建后从「API Key 管理」列表复制密钥。请使用 API Key，不要填写旧版 APP ID。'
    ]
  },
  {
    heading: '3. 保存到输入法',
    lines: [
      '在输入法面板打开「设置 > 语音输入」，点击「点此输入 API Key」，使用「粘贴」按钮（粘贴成功会自动加密保存），或手动输入后点击「保存」。保存前会先向语音服务建立一次实时识别连接验证 Key，验证通过才写入安全存储。保存或粘贴自动保存成功后，原输入栏会展开绿色胶囊并显示「API Key 保存成功并生效」，失败时会显示红色胶囊、圆形感叹号警示图标和具体原因。点击「取消」可立即关闭 Key 输入栏并恢复进入前的界面。首次长按空格键、点击工具栏语音输入或物理键盘左 Alt 时，系统会请求麦克风权限，授权成功后会自动回到键盘。',
      '如果首次拒绝，输入法会提示「未获得麦克风权限」；点击「去开启」或再次长按语音键，会打开系统的权限设置引导。连续拒绝后可在系统设置中手动开启寅虎输入法的麦克风权限。',
      '主应用设置页和输入法面板都提供 API Key、输出模式和语音热词配置。两者共用本机输入法共享沙箱中的配置，键盘语音会直接使用这里保存的内容。不要把 Key 发给他人，也不要写进公开文档。'
    ]
  },
  {
    heading: '4. 提高专有词准确率',
    lines: [
      '语音识别使用 seed-asr-realtime-2.0 的高准确率档位。仍容易混淆人名、品牌或专业术语时，可在「设置 > 语音输入」中设置语音热词，多个词用逗号、顿号或换行分隔。',
      '例如常说的「接入」被识别成「揭露」，可把「接入」加入热词。建议只保留确实容易识别错误的短词，避免加入大量泛词影响识别。热词是识别提示，不保证每次命中。'
    ]
  },
  {
    heading: '5. 如果无法识别',
    lines: [
      '检查输入法「完整体验模式」、麦克风权限、Key 所属项目及语音识别服务开通状态。',
      '控制台入口：' + VOICE_KEY_CONSOLE_URL,
      '官方实时语音识别文档：' + VOICE_KEY_OFFICIAL_DOC_URL
    ]
  },
  {
    heading: '6. 切换到小艺（本地离线）',
    lines: [
      '在「设置 > 语音输入」将识别引擎切换为「小艺（本地离线）」即可，无需配置 API Key，录音在设备端侧识别、不上传云端。',
      '小艺仅支持中文普通话，语音引擎资源是否预置取决于设备与系统版本；热词仅采用其中 2–20 个字符的词。若提示本地模型不可用或初始化失败，请检查系统语音资源或改用豆包引擎。'
    ]
  }
];
