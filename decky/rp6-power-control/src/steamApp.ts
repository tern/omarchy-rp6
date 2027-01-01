import { Router } from "@decky/ui";

export interface RunningAppInfo {
  appId: string;
  appName: string;
}

export function getRunningApp(): RunningAppInfo {
  try {
    const app = (
      Router as unknown as {
        MainRunningApp?: { appid?: string | number; display_name?: string };
      }
    ).MainRunningApp;
    if (!app || app.appid === undefined || app.appid === null) {
      return { appId: "", appName: "" };
    }
    const id = String(app.appid).trim();
    if (!id || id === "0" || id === "769") {
      return { appId: "", appName: "" };
    }
    return {
      appId: id,
      appName: (app.display_name ?? "").trim(),
    };
  } catch {
    return { appId: "", appName: "" };
  }
}
