import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import router from '@ohos.router';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { checkImeSetup } from '../inputmethod/ImeSetup';
import { requestClipboardPermissionWithGuide } from '../inputmethod/ClipboardPermission';
import {
  notifyPermissionStateChanged,
  startPermissionStateMonitoring,
  stopPermissionStateMonitoring
} from '../inputmethod/PermissionRefresh';
import { requestMicrophonePermissionWithGuide } from '../inputmethod/VoicePermission';
import { ensureSchemeResourcesPrepared } from '../inputmethod/SchemeResources';
import { findScheme } from '../inputmethod/SchemeCatalog';
import { openSharedStorage } from '../inputmethod/SharedStorage';

interface MainPageRouteParams {
  section?: string;
}

export default class EntryAbility extends UIAbility {
  private voicePermissionRequestPending: boolean = false;
  private voicePermissionRequesting: boolean = false;
  private clipboardPermissionRequestPending: boolean = false;
  private clipboardPermissionRequesting: boolean = false;
  private windowStage: window.WindowStage | undefined = undefined;
  private schemeResourcesPromise: Promise<void> | undefined = undefined;
  private entryPageLoaded: boolean = false;
  private pendingOpenMainPage: boolean = false;
  private pendingMainRoute: string = '';
  private pendingMainSection: string = '';

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.prepareSchemeResources();
    startPermissionStateMonitoring();
    this.captureOpenMainPage(want);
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
      this.schemeResourcesPromise = openSharedStorage(this.context).then(async (opened) => {
        const scheme = findScheme(opened.store.load().schemeId);
        await ensureSchemeResourcesPrepared(this.context, opened.storage.root, scheme);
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
      this.captureOpenMainPage(want);
      this.flushPendingMainPage(false);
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

  private captureOpenMainPage(want: Want): void {
    if (want.parameters?.openMainPage !== true) {
      return;
    }
    const route = want.parameters?.openMainPageRoute;
    const section = want.parameters?.openMainPageSection;
    this.pendingOpenMainPage = true;
    this.pendingMainRoute = typeof route === 'string' && route.length > 0 ? route : 'pages/Settings';
    this.pendingMainSection = typeof section === 'string' ? section : '';
  }

  private flushPendingMainPage(fromEntryPage: boolean): void {
    if (!this.pendingOpenMainPage || this.windowStage === undefined || !this.entryPageLoaded) {
      return;
    }
    const route = this.pendingMainRoute;
    const section = this.pendingMainSection;
    this.pendingOpenMainPage = false;
    this.pendingMainRoute = '';
    this.pendingMainSection = '';
    this.openMainPage(route, section, fromEntryPage);
  }

  private openMainPage(route: string = 'pages/Settings', section: string = '',
    fromEntryPage: boolean = false): void {
    if (this.windowStage === undefined) {
      this.pendingOpenMainPage = true;
      this.pendingMainRoute = route;
      this.pendingMainSection = section;
      return;
    }
    const target = route.length > 0 ? route : 'pages/Settings';
    try {
      const pageRouter = this.windowStage.getMainWindowSync().getUIContext().getRouter();
      const params: MainPageRouteParams | undefined = section.length > 0 ? { section: section } : undefined;
      const targetOptions: router.RouterOptions =
        params === undefined ? { url: target } : { url: target, params: params };
      if (fromEntryPage) {
        if (target !== 'pages/Settings') {
          pageRouter.replaceUrl(targetOptions).catch(() => {
            // Keep the current page when the target page is unavailable.
          });
        }
        return;
      }
      pageRouter.clear();
      pageRouter.replaceUrl(targetOptions).catch(() => {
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
    let setupReady = false;
    try {
      const state = await checkImeSetup(this.context.abilityInfo.bundleName);
      if (state.ready) {
        page = 'pages/Settings';
        setupReady = true;
      }
    } catch (_error) {
      // Fall back to the onboarding guide if the system state cannot be read.
    }
    try {
      await windowStage.loadContent(page);
      if (setupReady) {
        await this.waitForEntryPageReady(windowStage);
      }
      this.entryPageLoaded = true;
      if (setupReady) {
        this.flushPendingMainPage(true);
      } else {
        this.pendingOpenMainPage = false;
        this.pendingMainRoute = '';
        this.pendingMainSection = '';
      }
    } catch (_error) {
      // Keep the current page when the entry content cannot be loaded.
    }
    if (this.voicePermissionRequestPending) {
      this.voicePermissionRequestPending = false;
      this.requestVoiceMicrophonePermission();
    }
    if (this.clipboardPermissionRequestPending) {
      this.clipboardPermissionRequestPending = false;
      this.requestClipboardPermission();
    }
  }

  private async waitForEntryPageReady(windowStage: window.WindowStage): Promise<void> {
    const router = windowStage.getMainWindowSync().getUIContext().getRouter();
    for (let attempt = 0; attempt < 100; attempt++) {
      try {
        if (router.getState().index > 0) {
          return;
        }
      } catch (_error) {
        // The router is not ready until the first page is created.
      }
      await new Promise<void>((resolve) => {
        setTimeout(() => resolve(), 16);
      });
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

