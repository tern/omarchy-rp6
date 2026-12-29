import { callable } from "@decky/api";
import type { ActionResult, DoctorState, GameInfo, RepairAction } from "./types";

export const getState = callable<[], DoctorState>("get_state");
export const refreshGames = callable<[], GameInfo[]>("refresh_games");
export const setSettings = callable<[agent: string, autoApplySafe: boolean], DoctorState>("set_settings");
export const saveLaunchOptionBackup = callable<
  [appId: string, originalOptions: string, force?: boolean],
  boolean
>("save_launch_option_backup");
export const getLaunchOptionBackup = callable<[appId: string], string | null>("get_launch_option_backup");
export const clearLaunchOptionBackup = callable<[appId: string], boolean>("clear_launch_option_backup");
export const computeProtonLogOptions = callable<
  [currentOptions: string, enable: boolean],
  string
>("compute_proton_log_options");
export const startDiagnosis = callable<
  [appId: string, symptom: string, agent: string, currentLaunchOptions: string],
  { started: boolean; message: string }
>("start_diagnosis");
export const applyAction = callable<
  [appId: string, action: RepairAction],
  ActionResult
>("apply_action");
