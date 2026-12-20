import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { preferences } from '@kit.ArkData';

export const READ_PASTEBOARD_PERMISSION: Permissions = 'ohos.permission.READ_PASTEBOARD';

const PREFERENCES_NAME: string = 'clipboard_permission_state';
const PRIMARY_REQUESTED_KEY: string = 'clipboard_primary_requested';
const PERMISSION_INVALID: number = 2;

export interface ClipboardPermissionResult {
  granted: boolean;
  dialogShown: boolean;
  settingsGuideUsed: boolean;
  failed: boolean;
  errorCode: number;
}

let primaryRequestRemembered: boolean = false;

function permissionResult(granted: boolean, dialogShown: boolean, settingsGuideUsed: boolean,
  failed: boolean, errorCode: number): ClipboardPermissionResult {
  return {
    granted: granted,
    dialogShown: dialogShown,
    settingsGuideUsed: settingsGuideUsed,
    failed: failed,
    errorCode: errorCode
  };
}

export function hasClipboardPermission(): boolean {
  try {
    const info = bundleManager.getBundleInfoForSelfSync(
      bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
    return abilityAccessCtrl.createAtManager().checkAccessTokenSync(
      info.appInfo.accessTokenId, READ_PASTEBOARD_PERMISSION) ===
      abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
  } catch (_error) {
    return false;
  }
}

function hasPrimaryRequestBeenMade(context: common.UIAbilityContext): boolean {
  if (primaryRequestRemembered) {
    return true;
  }
  try {
    const store = preferences.getPreferencesSync(context, { name: PREFERENCES_NAME });
    primaryRequestRemembered = store.getSync(PRIMARY_REQUESTED_KEY, false) === true;
  } catch (_error) {
    // Fall back to the process-local marker if preferences are temporarily unavailable.
  }
  return primaryRequestRemembered;
}

function rememberPrimaryRequest(context: common.UIAbilityContext): void {
  primaryRequestRemembered = true;
  try {
    const store = preferences.getPreferencesSync(context, { name: PREFERENCES_NAME });
    store.putSync(PRIMARY_REQUESTED_KEY, true);
    store.flush().catch(() => {
      // The in-memory marker still prevents an automatic second dialog in this process.
    });
  } catch (_error) {
    // The in-memory marker still protects this session.
  }
}

async function requestPrimaryPermission(context: common.UIAbilityContext,
  rememberRequest: boolean): Promise<ClipboardPermissionResult> {
  if (rememberRequest) {
    rememberPrimaryRequest(context);
  }
  try {
    const manager = abilityAccessCtrl.createAtManager();
    const result = await manager.requestPermissionsFromUser(context, [READ_PASTEBOARD_PERMISSION]);
    if (hasClipboardPermission()) {
      return permissionResult(true, true, false, false, 0);
    }
    const resultCode = result.authResults.length > 0 ? result.authResults[0] :
      abilityAccessCtrl.GrantStatus.PERMISSION_DENIED;
    if (resultCode === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
      return permissionResult(true, true, false, false, 0);
    }
    const dialogShown = result.dialogShownResults !== undefined &&
      result.dialogShownResults.length > 0 && result.dialogShownResults[0] === true;
    const invalid = result.authResults.length === 0 || result.authResults[0] === PERMISSION_INVALID;
    return permissionResult(false, dialogShown, false, invalid, 0);
  } catch (error) {
    const code = (error as BusinessError).code;
    if (code === 12100011 || hasClipboardPermission()) {
      return permissionResult(true, false, false, false, code);
    }
    return permissionResult(false, false, false, true, code);
  }
}

export async function requestClipboardPermissionWithGuide(
  context: common.UIAbilityContext): Promise<ClipboardPermissionResult> {
  if (hasClipboardPermission()) {
    return permissionResult(true, false, false, false, 0);
  }

  if (!hasPrimaryRequestBeenMade(context)) {
    return requestPrimaryPermission(context, true);
  }

  try {
    const manager = abilityAccessCtrl.createAtManager();
    const statuses = await manager.requestPermissionOnSetting(context, [READ_PASTEBOARD_PERMISSION]);
    const granted = hasClipboardPermission() ||
      (statuses.length > 0 && statuses[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED);
    return permissionResult(granted, false, true, false, 0);
  } catch (error) {
    const code = (error as BusinessError).code;
    if (code === 12100011 || hasClipboardPermission()) {
      return permissionResult(true, false, true, false, code);
    }
    if (code === 12100012) {
      // The persisted marker can be stale if app data was restored without the OS permission state.
      return requestPrimaryPermission(context, false);
    }
    return permissionResult(false, false, true, true, code);
  }
}
