export type ProfileId = "eco" | "balanced" | "performance" | "max";
export type FanOverride = "follow" | "quiet" | "balanced" | "performance" | "auto";
export type PowerScope = "global" | "game";

export interface ProfileMeta {
  id: ProfileId;
  label: string;
  summary: string;
  cpu_max_mhz: {
    policy0: number;
    policy3: number;
    policy7: number;
  };
  gpu_max_mhz: number;
  gpu_gov: string;
  linked_fan: string;
}

export interface PolicyTelemetry {
  cur_mhz: number;
  max_mhz: number;
  gov: string;
}

export interface PowerTelemetry {
  cpu: {
    policies: {
      policy0: PolicyTelemetry;
      policy3: PolicyTelemetry;
      policy7: PolicyTelemetry;
    };
    temp_c: number | null;
    cpu7_temp_c: number | null;
  };
  gpu: {
    cur_mhz: number;
    max_mhz: number;
    gov: string;
    temp_c: number | null;
  };
  fan: {
    mode: string;
    rpm: number;
    pwm: number;
  };
  battery: {
    percent: number;
    status: string;
    temp_c: number | null;
    watt: number | null;
    discharging: boolean;
  };
}

export interface RgbPresetMeta {
  id: string;
  label: string;
  color: string;
}

export interface RgbState {
  enabled: boolean;
  preset: string;
  color: string;
  brightness: number;
  available: boolean;
  presets: RgbPresetMeta[];
}

export interface PowerState {
  global: {
    profile: ProfileId;
    fan_override: FanOverride;
    effective_fan: string;
  };
  per_game_enabled: boolean;
  per_game_entry: {
    name: string;
    profile: ProfileId;
    fan_override: FanOverride;
  } | null;
  active: {
    scope: PowerScope;
    app_id: string;
    app_name: string;
    profile: ProfileId;
    fan_override: FanOverride;
    effective_fan: string;
  };
  running_app: {
    app_id: string;
    app_name: string;
  };
  profiles: ProfileMeta[];
  telemetry: PowerTelemetry;
  rgb?: RgbState;
  switched?: boolean;
  toast_msg?: string;
}
