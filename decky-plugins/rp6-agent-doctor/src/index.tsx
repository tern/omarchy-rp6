import {
  ButtonItem,
  DropdownItem,
  PanelSection,
  PanelSectionRow,
  staticClasses,
  TextField,
  ToggleField,
} from "@decky/ui";
import { addEventListener, definePlugin, removeEventListener, toaster } from "@decky/api";
import { useCallback, useEffect, useMemo, useState } from "react";
import { FaStethoscope } from "react-icons/fa";
import {
  applyAction,
  clearLaunchOptionBackup,
  computeProtonLogOptions,
  getState,
  refreshGames,
  saveLaunchOptionBackup,
  setSettings,
  startDiagnosis,
} from "./api";
import { getAppLaunchOptions, getRunningAppId, setAppLaunchOptions } from "./steamBridge";
import type { DoctorState, RepairAction } from "./types";

const SYMPTOM_PRESETS = [
  "遊戲無法啟動，按開始後閃退或沒有畫面",
  "畫面黑屏或卡在灰畫面不動",
  "手把按鍵沒反應或操作異常",
  "畫面破圖、閃爍或嚴重卡頓",
];

function severityLabel(sev: string): string {
  if (sev === "error") return "異常";
  if (sev === "ok") return "正常";
  return "提醒";
}

function severityColor(sev: string): string {
  if (sev === "error") return "#ff6b6b";
  if (sev === "ok") return "#51cf66";
  return "#ffd43b";
}

function Content() {
  const [state, setState] = useState<DoctorState | null>(null);
  const [selectedAppId, setSelectedAppId] = useState<string>("");
  const [liveLaunchOpts, setLiveLaunchOpts] = useState<string>("");
  const [symptom, setSymptom] = useState<string>(SYMPTOM_PRESETS[0]);
  const [busyMsg, setBusyMsg] = useState<string>("");

  const syncLaunchOptions = useCallback(async (appId: string, fallback = "") => {
    if (!appId) {
      setLiveLaunchOpts("");
      return;
    }
    const opts = await getAppLaunchOptions(appId, fallback);
    setLiveLaunchOpts(opts);
  }, []);

  const loadInitial = useCallback(async () => {
    try {
      const s = await getState();
      setState(s);
      const runningId = getRunningAppId();
      const defaultApp =
        runningId ||
        s.selected_app_id ||
        s.games.find((g) => !g.is_tool)?.app_id ||
        s.games[0]?.app_id ||
        "";
      setSelectedAppId(defaultApp);
      const gameFallback = s.games.find((g) => g.app_id === defaultApp)?.launch_options ?? "";
      await syncLaunchOptions(defaultApp, gameFallback);
    } catch (err) {
      setBusyMsg(`無法連線後端：${String(err)}`);
    }
  }, [syncLaunchOptions]);

  useEffect(() => {
    void loadInitial();
    const listener = (next: DoctorState) => {
      setState(next);
      if (next.running) {
        setBusyMsg(next.status_text);
      } else {
        setBusyMsg("");
      }
    };
    addEventListener<[DoctorState]>("rp6_doctor_update", listener);
    return () => {
      removeEventListener("rp6_doctor_update", listener);
    };
  }, [loadInitial]);

  const realGames = useMemo(() => {
    if (!state) return [];
    const primary = state.games.filter((g) => !g.is_tool);
    return primary.length > 0 ? primary : state.games;
  }, [state]);

  const selectedGame = useMemo(
    () => state?.games.find((g) => g.app_id === selectedAppId) ?? null,
    [state, selectedAppId]
  );

  const protonLogEnabled = useMemo(
    () => liveLaunchOpts.includes("PROTON_LOG=1"),
    [liveLaunchOpts]
  );

  const backupValue = selectedAppId ? state?.launch_option_backups?.[selectedAppId] : undefined;

  const onSelectGame = async (appId: string) => {
    setSelectedAppId(appId);
    const fallback = state?.games.find((g) => g.app_id === appId)?.launch_options ?? "";
    await syncLaunchOptions(appId, fallback);
  };

  const onRefresh = async () => {
    const games = await refreshGames();
    setState((prev) => (prev ? { ...prev, games } : prev));
    if (selectedAppId) {
      const fallback = games.find((g) => g.app_id === selectedAppId)?.launch_options ?? "";
      await syncLaunchOptions(selectedAppId, fallback);
    }
    toaster.toast({ title: "RP6 Agent Doctor", body: `已重新整理（${games.length} 項）` });
  };

  const onToggleProtonLog = async (enable: boolean) => {
    if (!selectedAppId) return;
    if (enable) {
      await saveLaunchOptionBackup(selectedAppId, liveLaunchOpts, false);
    }
    const updated = await computeProtonLogOptions(liveLaunchOpts, enable);
    if (setAppLaunchOptions(selectedAppId, updated)) {
      setLiveLaunchOpts(updated);
      if (!enable && backupValue !== undefined) {
        await clearLaunchOptionBackup(selectedAppId);
      }
      const next = await getState();
      setState(next);
    }
  };

  const onDiagnose = async () => {
    if (!selectedAppId || !state) return;
    const latestOpts = await getAppLaunchOptions(selectedAppId, liveLaunchOpts);
    setLiveLaunchOpts(latestOpts);
    const res = await startDiagnosis(selectedAppId, symptom, state.selected_agent, latestOpts);
    if (!res.started) {
      toaster.toast({ title: "RP6 Agent Doctor", body: res.message });
    }
  };

  const onApplyLaunchOptions = async (options: string) => {
    if (!selectedAppId) return;
    await saveLaunchOptionBackup(selectedAppId, liveLaunchOpts, false);
    if (setAppLaunchOptions(selectedAppId, options)) {
      setLiveLaunchOpts(options);
      const next = await getState();
      setState(next);
    }
  };

  const onRestoreBackup = async () => {
    if (!selectedAppId || backupValue === undefined) return;
    if (setAppLaunchOptions(selectedAppId, backupValue)) {
      setLiveLaunchOpts(backupValue);
      await clearLaunchOptionBackup(selectedAppId);
      const next = await getState();
      setState(next);
    }
  };

  const onRunAction = async (action: RepairAction) => {
    if (!selectedAppId) return;
    if (action.type === "set_launch_options") {
      await onApplyLaunchOptions(action.value);
      return;
    }
    const res = await applyAction(selectedAppId, action);
    toaster.toast({ title: "RP6 Agent Doctor", body: res.message });
    const next = await getState();
    setState(next);
  };

  const onChangeAgent = async (agentId: string) => {
    if (!state) return;
    const next = await setSettings(agentId, state.auto_apply_safe);
    setState(next);
  };

  const onToggleAutoApply = async (enabled: boolean) => {
    if (!state) return;
    const next = await setSettings(state.selected_agent, enabled);
    setState(next);
  };

  if (!state) {
    return (
      <PanelSection title="RP6 Agent Doctor">
        <PanelSectionRow>
          <div>{busyMsg || "正在載入診斷外掛..."}</div>
        </PanelSectionRow>
      </PanelSection>
    );
  }

  const diag = state.last_diagnosis;
  const isDiagForSelected = diag && state.last_report?.app_id === selectedAppId;

  return (
    <>
      <PanelSection title="遊戲與日誌">
        <PanelSectionRow>
          <DropdownItem
            label="目標遊戲"
            menuLabel="選擇要除錯的遊戲"
            rgOptions={realGames.map((g) => ({
              label: `${g.name} (${g.app_id})${g.quick_exit ? " [閃退]" : ""}`,
              data: g.app_id,
            }))}
            selectedOption={selectedAppId}
            onChange={(opt) => void onSelectGame(String(opt.data))}
          />
        </PanelSectionRow>

        {selectedGame && (
          <PanelSectionRow>
            <div style={{ fontSize: "12px", opacity: 0.85, lineHeight: 1.4 }}>
              <div>相容層：{selectedGame.compat_tool || "預設"}</div>
              <div>
                啟動選項：
                <code style={{ wordBreak: "break-all" }}>{liveLaunchOpts || "（無）"}</code>
              </div>
              <div>
                狀態：
                {selectedGame.has_proton_log ? "已有 PROTON_LOG" : "尚無 PROTON_LOG"}
                {selectedGame.last_exit_code !== null ? ` · 上次 exit ${selectedGame.last_exit_code}` : ""}
              </div>
            </div>
          </PanelSectionRow>
        )}

        <PanelSectionRow>
          <ToggleField
            label="開啟 PROTON_LOG 抓日誌"
            description="自動寫入 /tmp/rp6-agent-doctor，並備份原啟動選項"
            checked={protonLogEnabled}
            onChange={(v) => void onToggleProtonLog(v)}
          />
        </PanelSectionRow>

        <PanelSectionRow>
          <ButtonItem layout="below" onClick={() => void onRefresh()}>
            重新整理遊戲與日誌狀態
          </ButtonItem>
        </PanelSectionRow>
      </PanelSection>

      <PanelSection title="Agent 除錯分析">
        <PanelSectionRow>
          <DropdownItem
            label="常見症狀"
            menuLabel="選擇常見症狀"
            rgOptions={SYMPTOM_PRESETS.map((s) => ({ label: s, data: s }))}
            selectedOption={SYMPTOM_PRESETS.includes(symptom) ? symptom : ""}
            onChange={(opt) => setSymptom(String(opt.data))}
          />
        </PanelSectionRow>

        <PanelSectionRow>
          <TextField
            label="補充描述"
            value={symptom}
            onChange={(e) => setSymptom(e.target.value)}
          />
        </PanelSectionRow>

        <PanelSectionRow>
          <ButtonItem
            layout="below"
            disabled={state.running || !selectedAppId}
            onClick={() => void onDiagnose()}
          >
            {state.running ? state.status_text || "分析中..." : "呼叫 Agent 除錯分析"}
          </ButtonItem>
        </PanelSectionRow>

        {busyMsg && (
          <PanelSectionRow>
            <div style={{ fontSize: "12px", color: "#ffd43b" }}>{busyMsg}</div>
          </PanelSectionRow>
        )}
      </PanelSection>

      {diag && (
        <PanelSection title={`診斷結果${isDiagForSelected ? "" : `（AppID ${state.last_report?.app_id ?? ""}）`}`}>
          <PanelSectionRow>
            <div style={{ fontSize: "12px", lineHeight: 1.45 }}>
              <div style={{ fontWeight: 700, color: severityColor(diag.severity) }}>
                [{severityLabel(diag.severity)} · {diag.agent}] {diag.summary}
              </div>
              <div style={{ marginTop: "6px", whiteSpace: "pre-wrap", wordBreak: "break-word" }}>
                {diag.root_cause}
              </div>
              {diag.notes.length > 0 && (
                <div style={{ marginTop: "6px", opacity: 0.85 }}>
                  {diag.notes.map((n, i) => (
                    <div key={i}>• {n}</div>
                  ))}
                </div>
              )}
            </div>
          </PanelSectionRow>

          {diag.recommended_launch_options !== null && (
            <PanelSectionRow>
              <ButtonItem
                layout="below"
                onClick={() => void onApplyLaunchOptions(diag.recommended_launch_options ?? "")}
              >
                {diag.recommended_launch_options === ""
                  ? "套用建議：清空啟動選項"
                  : "套用建議啟動選項"}
              </ButtonItem>
            </PanelSectionRow>
          )}

          {diag.recommended_actions.map((act) => (
            <PanelSectionRow key={act.id}>
              <ButtonItem
                layout="below"
                description={act.description}
                onClick={() => void onRunAction(act)}
              >
                {act.title}
              </ButtonItem>
            </PanelSectionRow>
          ))}

          {backupValue !== undefined && (
            <PanelSectionRow>
              <ButtonItem layout="below" onClick={() => void onRestoreBackup()}>
                還原原本啟動選項
              </ButtonItem>
            </PanelSectionRow>
          )}
        </PanelSection>
      )}

      <PanelSection title="Agent 設定">
        <PanelSectionRow>
          <DropdownItem
            label="後端 Agent"
            menuLabel="選擇診斷用的 AI Agent"
            rgOptions={[
              { label: "自動選擇（codex → grok → agy）", data: "auto" },
              ...state.agents.map((a) => ({
                label: `${a.label}${!a.installed ? "（未安裝）" : a.auth_ready ? "（就緒）" : "（需登入）"}`,
                data: a.id,
              })),
            ]}
            selectedOption={state.selected_agent}
            onChange={(opt) => void onChangeAgent(String(opt.data))}
          />
        </PanelSectionRow>
        <PanelSectionRow>
          <ToggleField
            label="預留：自動套用安全修復"
            description="目前仍由手動點擊按鈕確認後套用"
            checked={state.auto_apply_safe}
            onChange={(v) => void onToggleAutoApply(v)}
          />
        </PanelSectionRow>
      </PanelSection>
    </>
  );
}

export default definePlugin(() => ({
  name: "RP6 Agent Doctor",
  titleView: <div className={staticClasses.Title}>RP6 Agent Doctor</div>,
  content: <Content />,
  icon: <FaStethoscope />,
  onDismount() {
    // Cleanup handled by React useEffect unmount.
  },
}));
