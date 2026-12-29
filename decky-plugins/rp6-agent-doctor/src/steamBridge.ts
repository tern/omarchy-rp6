import { toaster } from "@decky/api";
import { Router } from "@decky/ui";

interface SteamAppsBridge {
  RegisterForAppDetails?: (
    appId: number,
    cb: (details: { strLaunchOptions?: string }) => void
  ) => { unregister?: () => void };
  SetAppLaunchOptions?: (appId: number, options: string) => void;
}

function getSteamApps(): SteamAppsBridge | undefined {
  return (window as unknown as { SteamClient?: { Apps?: SteamAppsBridge } }).SteamClient?.Apps;
}

export function getRunningAppId(): string {
  try {
    const app = (Router as unknown as { MainRunningApp?: { appid?: string | number } }).MainRunningApp;
    if (app && app.appid !== undefined && app.appid !== null) {
      return String(app.appid);
    }
  } catch {
    // Ignore when not in a running app context.
  }
  return "";
}

export async function getAppLaunchOptions(appId: string, fallback = ""): Promise<string> {
  const numeric = Number(appId);
  const reg = getSteamApps()?.RegisterForAppDetails;
  if (!reg || !Number.isFinite(numeric)) {
    return fallback;
  }
  return new Promise<string>((resolve) => {
    let settled = false;
    let sub: { unregister?: () => void } | undefined;
    const timer = window.setTimeout(() => {
      if (!settled) {
        settled = true;
        try {
          sub?.unregister?.();
        } catch {
          // noop
        }
        resolve(fallback);
      }
    }, 1200);

    try {
      sub = reg(numeric, (details) => {
        if (!settled) {
          settled = true;
          window.clearTimeout(timer);
          try {
            sub?.unregister?.();
          } catch {
            // noop
          }
          resolve(details?.strLaunchOptions ?? "");
        }
      });
    } catch {
      window.clearTimeout(timer);
      resolve(fallback);
    }
  });
}

export function setAppLaunchOptions(appId: string, options: string): boolean {
  const numeric = Number(appId);
  const setter = getSteamApps()?.SetAppLaunchOptions;
  if (!setter || !Number.isFinite(numeric)) {
    toaster.toast({
      title: "RP6 Agent Doctor",
      body: "無法呼叫 SteamClient.Apps.SetAppLaunchOptions",
    });
    return false;
  }
  try {
    setter(numeric, options);
    toaster.toast({
      title: "RP6 Agent Doctor",
      body: options ? "已更新 Steam 啟動選項" : "已清空 Steam 啟動選項",
    });
    return true;
  } catch (err) {
    toaster.toast({
      title: "RP6 Agent Doctor",
      body: `更新啟動選項失敗：${String(err)}`,
    });
    return false;
  }
}
