import { UIContext } from '@kit.ArkUI';
import { inputMethod } from '@kit.IMEKit';

export interface ImeSetupState {
  enabled: boolean;
  selected: boolean;
  ready: boolean;
}

function matchesBundleName(property: inputMethod.InputMethodProperty, bundleName: string): boolean {
  return property.name === bundleName;
}

export async function checkImeSetup(bundleName: string): Promise<ImeSetupState> {
  let enabled = false;
  try {
    const enabledMethods = await inputMethod.getSetting().getInputMethods(true);
    for (let index = 0; index < enabledMethods.length; index++) {
      if (enabledMethods[index].name === bundleName) {
        enabled = true;
        break;
      }
    }
  } catch (_error) {
    // Treat the method as not enabled if the system query is temporarily unavailable.
  }

  let selected = false;
  try {
    selected = matchesBundleName(inputMethod.getDefaultInputMethod(), bundleName);
  } catch (_error) {
    // Fall back to the current input method below.
  }
  if (!selected) {
    try {
      selected = matchesBundleName(inputMethod.getCurrentInputMethod(), bundleName);
    } catch (_error) {
      // Keep the previous selection state if the system query is unavailable.
    }
  }

  return {
    enabled: enabled,
    selected: selected,
    ready: enabled && selected
  };
}

export async function redirectToOnboardingIfNeeded(uiContext: UIContext,
  bundleName: string): Promise<boolean> {
  const state = await checkImeSetup(bundleName);
  if (state.ready) {
    return false;
  }
  const router = uiContext.getRouter();
  await router.replaceUrl({ url: 'pages/Onboarding' });
  router.clear();
  return true;
}
