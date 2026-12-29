export interface AgentInfo {
  id: string;
  label: string;
  installed: boolean;
  path: string;
  auth_ready: boolean;
}

export interface GameInfo {
  app_id: string;
  name: string;
  install_dir: string;
  build_id: string;
  language: string;
  last_played: number;
  is_tool: boolean;
  compat_tool: string;
  launch_options: string;
  last_start: string;
  last_exit: string;
  last_exit_code: number | null;
  last_duration_sec: number | null;
  quick_exit: boolean;
  has_proton_log: boolean;
}

export interface CompactReport {
  app_id: string;
  name: string;
  captured_at: string;
  launch_options: string;
  compat_tool: string;
  report_path: string;
  has_proton_log: boolean;
  engine_log_count: number;
  quick_exit: boolean;
  last_exit_code: number | null;
}

export interface RepairAction {
  id: string;
  title: string;
  description: string;
  type: "set_launch_options" | "remove_file" | "clear_shader_cache" | "shell_command";
  value: string;
  safe: boolean;
}

export interface DiagnosisResult {
  agent: string;
  parsed: boolean;
  severity: "error" | "warning" | "ok";
  summary: string;
  root_cause: string;
  recommended_launch_options: string | null;
  recommended_actions: RepairAction[];
  notes: string[];
  raw: string;
}

export interface ActionResult {
  ok: boolean;
  message: string;
  stdout?: string;
  stderr?: string;
  returncode?: number;
  handled_by_frontend?: boolean;
}

export interface DoctorState {
  running: boolean;
  phase: "idle" | "collecting" | "analyzing" | "done" | "error";
  status_text: string;
  selected_app_id: string;
  selected_agent: string;
  auto_apply_safe: boolean;
  agents: AgentInfo[];
  games: GameInfo[];
  last_report: CompactReport | null;
  last_diagnosis: DiagnosisResult | null;
  launch_option_backups: Record<string, string>;
  last_action_result: ActionResult | null;
}
