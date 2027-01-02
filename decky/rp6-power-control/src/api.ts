import { callable } from "@decky/api";
import type { FanOverride, PowerScope, PowerState, ProfileId } from "./types";

export const getState = callable<
  [runningAppId?: string, runningAppName?: string],
  PowerState
>("get_state");

export const setProfile = callable<
  [profile: ProfileId, scope: PowerScope, appId?: string, appName?: string],
  PowerState
>("set_profile");

export const setFanOverride = callable<
  [fanOverride: FanOverride, scope: PowerScope, appId?: string, appName?: string],
  PowerState
>("set_fan_override");

export const setPerGameEnabled = callable<
  [appId: string, appName: string, enabled: boolean],
  PowerState
>("set_per_game_enabled");

export const onRunningAppChanged = callable<
  [appId: string, appName: string],
  PowerState
>("on_running_app_changed");

export const setRgb = callable<
  [enabled: boolean, preset?: string, brightness?: number],
  PowerState
>("set_rgb");
