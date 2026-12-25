export type EditorKeyboardKind = 'letters' | 'number' | 'symbols';

// 数值对应 inputMethodEngine.PATTERN_*，显式写数值是为了不在 API 15 直接引用 @since 20/26 字段
const PATTERN_NULL_VALUE: number = 0;
const PATTERN_NUMBER_VALUE: number = 2;
const PATTERN_PHONE_VALUE: number = 3;
const PATTERN_DATETIME_VALUE: number = 4;
const PATTERN_EMAIL_VALUE: number = 5;
const PATTERN_URI_VALUE: number = 6;
const PATTERN_PASSWORD_VALUE: number = 7;
const PATTERN_PASSWORD_SCREEN_LOCK_VALUE: number = 8;
const PATTERN_PASSWORD_NUMBER_VALUE: number = 9;
const PATTERN_USER_NAME_VALUE: number = 10;
const PATTERN_NEW_PASSWORD_VALUE: number = 11;
const PATTERN_NUMBER_DECIMAL_VALUE: number = 12;
const PATTERN_ONE_TIME_CODE_VALUE: number = 13;
const PATTERN_ONE_TIME_CODE_NUMBER_VALUE: number = 15;

export function keyboardKindForPattern(inputPattern: number): EditorKeyboardKind {
  switch (inputPattern) {
    case PATTERN_NUMBER_VALUE:
    case PATTERN_PHONE_VALUE:
    case PATTERN_PASSWORD_NUMBER_VALUE:
    case PATTERN_NUMBER_DECIMAL_VALUE:
    case PATTERN_ONE_TIME_CODE_VALUE:
    case PATTERN_ONE_TIME_CODE_NUMBER_VALUE:
      return 'number';
    case PATTERN_DATETIME_VALUE:
      return 'symbols';
    default:
      return 'letters';
  }
}

export function wantsEnglishForPattern(inputPattern: number): boolean {
  switch (inputPattern) {
    case PATTERN_EMAIL_VALUE:
    case PATTERN_URI_VALUE:
    case PATTERN_USER_NAME_VALUE:
    case PATTERN_PASSWORD_VALUE:
    case PATTERN_PASSWORD_SCREEN_LOCK_VALUE:
    case PATTERN_NEW_PASSWORD_VALUE:
      return true;
    default:
      return false;
  }
}
