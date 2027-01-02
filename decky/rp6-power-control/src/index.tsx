import {
  DropdownItem,
  PanelSection,
  PanelSectionRow,
  SliderField,
  staticClasses,
  ToggleField,
} from "@decky/ui";
import { definePlugin, toaster } from "@decky/api";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { FaBolt } from "react-icons/fa";
import {
  getState,
  onRunningAppChanged,
  setFanOverride,
  setPerGameEnabled,
  setProfile,
  setRgb,
} from "./api";
import { getRunningApp } from "./steamApp";
import type { FanOverride, PowerScope, PowerState, ProfileId } from "./types";

const PROFILE_ORDER: ProfileId[] = ["eco", "balanced", "performance", "max"];

const PROFILE_NOTCHES = [
  { notchIndex: 0, label: "省電", value: 0 },
  { notchIndex: 1, label: "平衡", value: 1 },
  { notchIndex: 2, label: "效能", value: 2 },
  { notchIndex: 3, label: "極限", value: 3 },
];

const FAN_OPTIONS: { data: FanOverride; label: string }[] = [
  { data: "follow", label: "跟隨檔位" },
  { data: "quiet", label: "靜音 (quiet)" },
  { data: "balanced", label: "平衡 (balanced)" },
  { data: "performance", label: "效能 (performance)" },
  { data: "auto", label: "系統自動 (auto)" },
];

function formatFanLabel(mode: string): string {
  switch (mode) {
    case "quiet":
      return "靜音";
    case "balanced":
      return "平衡";
    case "performance":
      return "效能";
    case "auto":
      return "自動";
    default:
      return mode || "-";
  }
}

function formatTemp(val: number | null | undefined): string {
  return val === null || val === undefined ? "-" : `${val.toFixed(1)}°C`;
}

function formatBatteryStatus(status: string): string {
  switch (status) {
    case "Charging":
      return "充電中";
    case "Discharging":
      return "放電中";
    case "Full":
      return "已充飽";
    case "Not charging":
      return "未充電";
    default:
      return status || "-";
  }
}

function TelemetryRow({ label, value }: { label: string; value: string }) {
  return (
    <div
      style={{
        display: "flex",
        justifyContent: "space-between",
        alignItems: "center",
        fontSize: "12px",
        lineHeight: "1.45",
        padding: "2px 0",
      }}
    >
      <span style={{ color: "#9ba6b2" }}>{label}</span>
      <span style={{ color: "#f1f3f5", fontWeight: 500, textAlign: "right" }}>
        {value}
      </span>
    </div>
  );
}

function Content() {
  const [state, setState] = useState<PowerState | null>(null);
  const [errorMsg, setErrorMsg] = useState<string>("");
  const [busy, setBusy] = useState<boolean>(false);
  const reqSeqRef = useRef<number>(0);

  const refresh = useCallback(async () => {
    const seq = ++reqSeqRef.current;
    const app = getRunningApp();
    try {
      const next = await getState(app.appId, app.appName);
      if (seq === reqSeqRef.current) {
        setState(next);
        setErrorMsg("");
      }
    } catch (err) {
      if (seq === reqSeqRef.current) {
        setErrorMsg(`無法連線後端：${String(err)}`);
      }
    }
  }, []);

  useEffect(() => {
    void refresh();
    const timer = window.setInterval(() => {
      void refresh();
    }, 2000);
    return () => {
      window.clearInterval(timer);
    };
  }, [refresh]);

  const runningAppId = state?.running_app.app_id || "";
  const runningAppName = state?.running_app.app_name || "";
  const activeScope: PowerScope = state?.active.scope ?? "global";
  const activeProfile: ProfileId = state?.active.profile ?? "balanced";
  const activeFan: FanOverride = state?.active.fan_override ?? "follow";
  const sliderIndex = Math.max(0, PROFILE_ORDER.indexOf(activeProfile));

  const activeMeta = useMemo(
    () => state?.profiles.find((p) => p.id === activeProfile) ?? null,
    [state, activeProfile]
  );

  const profileDesc = useMemo(() => {
    if (!activeMeta) return "";
    const c = activeMeta.cpu_max_mhz;
    return `${activeMeta.summary}｜CPU ${c.policy0}/${c.policy3}/${c.policy7} MHz｜GPU ${activeMeta.gpu_max_mhz} MHz｜風扇 ${formatFanLabel(activeMeta.linked_fan)}`;
  }, [activeMeta]);

  const onChangeSlider = async (value: number) => {
    const idx = Math.max(0, Math.min(PROFILE_ORDER.length - 1, Math.round(value)));
    const nextProfile = PROFILE_ORDER[idx];
    if (nextProfile === activeProfile || busy) return;
    reqSeqRef.current += 1;
    setBusy(true);
    try {
      const next = await setProfile(
        nextProfile,
        activeScope,
        runningAppId,
        runningAppName
      );
      setState(next);
      setErrorMsg("");
    } catch (err) {
      setErrorMsg(`切換檔位失敗：${String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const onChangeFan = async (opt: { data: FanOverride }) => {
    reqSeqRef.current += 1;
    setBusy(true);
    try {
      const next = await setFanOverride(
        opt.data,
        activeScope,
        runningAppId,
        runningAppName
      );
      setState(next);
      setErrorMsg("");
    } catch (err) {
      setErrorMsg(`設定風扇失敗：${String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const onTogglePerGame = async (enabled: boolean) => {
    if (!runningAppId) return;
    reqSeqRef.current += 1;
    setBusy(true);
    try {
      const next = await setPerGameEnabled(runningAppId, runningAppName, enabled);
      setState(next);
      setErrorMsg("");
      toaster.toast({
        title: "RP6 Power Control",
        body: enabled
          ? `已啟用 ${runningAppName || `App ${runningAppId}`} 獨立設定`
          : "已切回全域設定",
      });
    } catch (err) {
      setErrorMsg(`切換獨立設定失敗：${String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const tel = state?.telemetry;
  const cpuPol = tel?.cpu.policies;
  const rgb = state?.rgb;
  const rgbOptions = useMemo(
    () =>
      (rgb?.presets ?? []).map((p) => ({
        data: p.id,
        label: p.label,
      })),
    [rgb?.presets]
  );

  const onToggleRgb = async (enabled: boolean) => {
    reqSeqRef.current += 1;
    setBusy(true);
    try {
      const next = await setRgb(enabled, "", -1);
      setState(next);
      setErrorMsg("");
    } catch (err) {
      setErrorMsg(`切換燈環失敗：${String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const onChangeRgbPreset = async (presetId: string) => {
    if (!rgb) return;
    reqSeqRef.current += 1;
    setBusy(true);
    try {
      const next = await setRgb(rgb.enabled, presetId, -1);
      setState(next);
      setErrorMsg("");
    } catch (err) {
      setErrorMsg(`切換燈色失敗：${String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  const onChangeRgbBrightness = async (value: number) => {
    if (!rgb) return;
    const clamped = Math.max(10, Math.min(100, Math.round(value)));
    if (clamped === rgb.brightness || busy) return;
    reqSeqRef.current += 1;
    setBusy(true);
    try {
      const next = await setRgb(rgb.enabled, "", clamped);
      setState(next);
      setErrorMsg("");
    } catch (err) {
      setErrorMsg(`調整亮度失敗：${String(err)}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <>
      <PanelSection title="效能檔位">
        {errorMsg && (
          <PanelSectionRow>
            <div style={{ color: "#ff6b6b", fontSize: "12px" }}>{errorMsg}</div>
          </PanelSectionRow>
        )}

        {runningAppId && (
          <PanelSectionRow>
            <ToggleField
              label="使用此遊戲獨立設定"
              description={runningAppName || `AppID ${runningAppId}`}
              checked={Boolean(state?.per_game_enabled)}
              disabled={busy}
              onChange={(val) => {
                void onTogglePerGame(val);
              }}
            />
          </PanelSectionRow>
        )}

        <PanelSectionRow>
          <div style={{ fontSize: "12px", color: "#9ba6b2", padding: "2px 0" }}>
            {activeScope === "game"
              ? `目前套用：遊戲獨立（${runningAppName || `App ${runningAppId}`}）`
              : "目前套用：全域設定"}
          </div>
        </PanelSectionRow>

        <PanelSectionRow>
          <SliderField
            label="效能模式"
            description={profileDesc}
            value={sliderIndex}
            min={0}
            max={3}
            step={1}
            notchCount={4}
            notchTicksVisible={true}
            notchLabels={PROFILE_NOTCHES}
            showValue={false}
            disabled={busy || !state}
            onChange={(val) => {
              void onChangeSlider(val);
            }}
          />
        </PanelSectionRow>

        <PanelSectionRow>
          <DropdownItem
            label="風扇覆寫"
            description={`目前生效：${formatFanLabel(state?.active.effective_fan ?? "")}`}
            menuLabel="選擇風扇模式"
            rgOptions={FAN_OPTIONS}
            selectedOption={activeFan}
            disabled={busy || !state}
            onChange={(opt) => {
              void onChangeFan({ data: opt.data as FanOverride });
            }}
          />
        </PanelSectionRow>
      </PanelSection>

      {rgb?.available && (
        <PanelSection title="搖桿燈環 (RGB)">
          <PanelSectionRow>
            <ToggleField
              label="啟用搖桿燈環"
              description="休眠時會自動熄燈，喚醒後還原"
              checked={Boolean(rgb.enabled)}
              disabled={busy}
              onChange={(val) => {
                void onToggleRgb(val);
              }}
            />
          </PanelSectionRow>

          {rgbOptions.length > 0 && (
            <PanelSectionRow>
              <DropdownItem
                label="燈效顏色"
                menuLabel="選擇燈效顏色"
                rgOptions={rgbOptions}
                selectedOption={rgb.preset}
                disabled={busy || !rgb.enabled}
                onChange={(opt) => {
                  void onChangeRgbPreset(String(opt.data));
                }}
              />
            </PanelSectionRow>
          )}

          <PanelSectionRow>
            <SliderField
              label="亮度"
              value={Math.max(10, Math.min(100, rgb.brightness || 40))}
              min={10}
              max={100}
              step={10}
              showValue={true}
              disabled={busy || !rgb.enabled}
              onChange={(val) => {
                void onChangeRgbBrightness(val);
              }}
            />
          </PanelSectionRow>
        </PanelSection>
      )}

      <PanelSection title="即時硬體狀態">
        <PanelSectionRow>
          {tel && cpuPol ? (
            <div style={{ width: "100%" }}>
              <TelemetryRow
                label="CPU 時脈"
                value={`${cpuPol.policy0.cur_mhz}/${cpuPol.policy3.cur_mhz}/${cpuPol.policy7.cur_mhz} MHz`}
              />
              <TelemetryRow
                label="CPU 上限"
                value={`${cpuPol.policy0.max_mhz}/${cpuPol.policy3.max_mhz}/${cpuPol.policy7.max_mhz} MHz`}
              />
              <TelemetryRow
                label="CPU 溫度"
                value={`叢集 ${formatTemp(tel.cpu.temp_c)} · X3 ${formatTemp(tel.cpu.cpu7_temp_c)}`}
              />
              <TelemetryRow
                label="GPU"
                value={`${tel.gpu.cur_mhz}/${tel.gpu.max_mhz} MHz · ${formatTemp(tel.gpu.temp_c)}`}
              />
              <TelemetryRow
                label="GPU 調度"
                value={tel.gpu.gov || "-"}
              />
              <TelemetryRow
                label="風扇"
                value={`${tel.fan.rpm} RPM · PWM ${tel.fan.pwm} · ${formatFanLabel(tel.fan.mode)}`}
              />
              <TelemetryRow
                label="電池"
                value={`${tel.battery.percent}% ${formatBatteryStatus(tel.battery.status)} · ${tel.battery.watt !== null ? `${tel.battery.watt.toFixed(1)}W` : "-"} · ${formatTemp(tel.battery.temp_c)}`}
              />
            </div>
          ) : (
            <div style={{ fontSize: "12px", color: "#9ba6b2" }}>讀取中…</div>
          )}
        </PanelSectionRow>
      </PanelSection>
    </>
  );
}

export default definePlugin(() => {
  let lastAppId = "";
  let initialized = false;

  const syncRunningApp = async () => {
    const app = getRunningApp();
    if (initialized && app.appId === lastAppId) {
      return;
    }
    initialized = true;
    lastAppId = app.appId;
    try {
      const res = await onRunningAppChanged(app.appId, app.appName);
      if (res?.switched && res.toast_msg) {
        toaster.toast({
          title: "RP6 Power Control",
          body: res.toast_msg,
        });
      }
    } catch {
      // Ignore transient errors during Steam startup/teardown.
    }
  };

  void syncRunningApp();
  const watcher = window.setInterval(() => {
    void syncRunningApp();
  }, 2000);

  return {
    name: "RP6 Power Control",
    titleView: <div className={staticClasses.Title}>RP6 Power Control</div>,
    content: <Content />,
    icon: <FaBolt />,
    onDismount() {
      window.clearInterval(watcher);
    },
  };
});
