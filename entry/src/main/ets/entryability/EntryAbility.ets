import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { checkImeSetup } from '../inputmethod/ImeSetup';
import { requestClipboardPermissionWithGuide } from '../inputmethod/ClipboardPermission';
import {
  notifyPermissionStateChanged,
  startPermissionStateMonitoring,
  stopPermissionStateMonitoring
} from '../inputmethod/PermissionRefresh';
import { requestMicrophonePermissionWithGuide } from '../inputmethod/VoicePermission';
import { ensureAllBuiltInSchemeResources } from '../inputmethod/SchemeResources';
import { resolveStorageRoot } from '../inputmethod/SharedStorage';

export default class EntryAbility extends UIAbility {
  private voicePermissionRequestPending: boolean = false;
  private voicePermissionRequesting: boolean = false;
  private clipboardPermissionRequestPending: boolean = false;
  private clipboardPermissionRequesting: boolean = false;
  private windowStage: window.WindowStage | undefined = undefined;
  private schemeResourcesPromise: Promise<void> | undefined = undefined;

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.prepareSchemeResources();
    startPermissionStateMonitoring();
    this.voicePermissionRequestPending = want.parameters?.voiceMicrophoneRequest === true;
    this.clipboardPermissionRequestPending = want.parameters?.clipboardPermissionRequest === true;
  }

  onForeground(): void {
    notifyPermissionStateChanged();
  }

  onDestroy(): void {
    stopPermissionStateMonitoring();
  }

  private prepareSchemeResources(): Promise<void> {
    if (this.schemeResourcesPromise === undefined) {
      this.schemeResourcesPromise = resolveStorageRoot(this.context).then(async (storage) => {
        await ensureAllBuiltInSchemeResources(this.context, storage.root);
      }).catch((error: Error) => {
        hilog.warn(0x0001, 'TigerMain', 'prepare scheme resources failed: %{public}s', error.message);
      });
    }
    return this.schemeResourcesPromise;
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.windowStage = windowStage;
    this.enableImmersiveWindow(windowStage);
    this.loadEntryPage(windowStage);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    if (want.parameters?.openMainPage === true) {
      this.openMainPage();
    }
    if (want.parameters?.voiceMicrophoneRequest === true) {
      this.voicePermissionRequestPending = false;
      this.requestVoiceMicrophonePermission();
    }
    if (want.parameters?.clipboardPermissionRequest === true) {
      this.clipboardPermissionRequestPending = false;
      this.requestClipboardPermission();
    }
  }

  private openMainPage(): void {
    if (this.windowStage === undefined) {
      return;
    }
    try {
      const router = this.windowStage.getMainWindowSync().getUIContext().getRouter();
      router.clear();
      router.replaceUrl({ url: 'pages/Settings' }).catch(() => {
        // Keep the current page when the router is temporarily unavailable.
      });
    } catch (_error) {
      // Keep the current page when the window is not ready yet.
    }
  }

  private async requestVoiceMicrophonePermission(): Promise<void> {
    if (this.voicePermissionRequesting) {
      return;
    }
    this.voicePermissionRequesting = true;
    let granted = false;
    try {
      const result = await requestMicrophonePermissionWithGuide(this.context);
      granted = result.granted;
    } catch (_error) {
      // The keyboard checks the resulting permission and reports a failure if it remains denied.
    } finally {
      this.voicePermissionRequesting = false;
    }
    if (granted) {
      this.returnToKeyboard();
    }
  }

  private async requestClipboardPermission(): Promise<void> {
    if (this.clipboardPermissionRequesting) {
      return;
    }
    this.clipboardPermissionRequesting = true;
    let granted = false;
    try {
      const result = await requestClipboardPermissionWithGuide(this.context);
      granted = result.granted;
    } catch (_error) {
      // The keyboard checks the resulting permission and reports a failure if it remains denied.
    } finally {
      this.clipboardPermissionRequesting = false;
    }
    if (granted) {
      this.returnToKeyboard();
    }
  }

  private returnToKeyboard(): void {
    try {
      this.context.terminateSelf().catch(() => {
        // Keep the permission page visible if the system rejects termination.
      });
    } catch (_error) {
      // Keep the permission page visible if the ability context is already unavailable.
    }
  }

  private async loadEntryPage(windowStage: window.WindowStage): Promise<void> {
    let page = 'pages/Onboarding';
    try {
      const state = await checkImeSetup(this.context.abilityInfo.bundleName);
      if (state.ready) {
        page = 'pages/Settings';
      }
    } catch (_error) {
      // Fall back to the onboarding guide if the system state cannot be read.
    }
    windowStage.loadContent(page);
    if (this.voicePermissionRequestPending) {
      this.voicePermissionRequestPending = false;
      this.requestVoiceMicrophonePermission();
    }
    if (this.clipboardPermissionRequestPending) {
      this.clipboardPermissionRequestPending = false;
      this.requestClipboardPermission();
    }
  }

  private async enableImmersiveWindow(windowStage: window.WindowStage): Promise<void> {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      await mainWindow.setWindowLayoutFullScreen(true);
      await mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000'
      });
    } catch (_error) {
      // Keep the default non-immersive layout if the window manager rejects the request.
    }
  }
}

