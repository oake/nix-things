import { callable, definePlugin, toaster } from "@decky/api";
import {
  PanelSection,
  PanelSectionRow,
  SliderField,
  ToggleField,
  findSP,
  getGamepadNavigationTrees,
  staticClasses,
} from "@decky/ui";
import { useEffect, useRef, useState } from "react";

type Resolution = "1920x1080" | "2560x1440" | "3840x2160";
type Framerate = 30 | 60 | 120;
interface State {
  streaming: boolean;
  resolution: Resolution;
  fps: Framerate;
}
type Settings = Pick<State, "resolution" | "fps">;

const getState = callable<[], State>("get_state");
const setStreaming = callable<[enabled: boolean], State>("set_streaming");
const toggleStreaming = callable<[], State>("toggle_streaming");
const setSettings = callable<[resolution: Resolution, fps: Framerate], State>("set_settings");

// slider notches, low to high
interface Notch<T> {
  value: T;
  label: string;
}
const RESOLUTIONS: Notch<Resolution>[] = [
  { value: "1920x1080", label: "1080p" },
  { value: "2560x1440", label: "1440p" },
  { value: "3840x2160", label: "4K" },
];
const FRAMERATES: Notch<Framerate>[] = ([30, 60, 120] as const).map((f) => ({ value: f, label: `${f} FPS` }));

// shared state, polled in the background so the LIVE badge works without opening the panel
let state: State = { streaming: false, resolution: "3840x2160", fps: 60 };
const listeners = new Set<(state: State) => void>();
function update(next: State) {
  state = next;
  syncBadge();
  listeners.forEach((fn) => fn(state));
}
function refresh() {
  return getState()
    .then(update)
    .catch(() => {});
}

// LIVE badge in the Steam header, left of the header icons. The header exists in several Steam windows
// (the full Steam-button bar, and the right-hand part shown with the Quick Access menu in game), so
// every window with a gamepad nav tree gets checked.
const BADGE_CLASS = "game-stream-live-badge";

interface NavTree {
  m_Root?: { m_element?: Element };
  Root?: { Element?: Element };
}

function steamDocuments() {
  const docs = new Set<Document>();
  const sp = findSP();
  if (sp) docs.add(sp.document);
  for (const tree of (getGamepadNavigationTrees() ?? []) as NavTree[]) {
    const doc = (tree?.m_Root?.m_element ?? tree?.Root?.Element)?.ownerDocument;
    if (doc) docs.add(doc);
  }
  return docs;
}

function createBadge(doc: Document) {
  const badge = doc.createElement("div");
  badge.className = BADGE_CLASS;
  badge.textContent = "LIVE";
  Object.assign(badge.style, {
    alignSelf: "center",
    flexShrink: "0",
    margin: "0 8px",
    padding: "0 8px",
    borderRadius: "4px",
    background: "#e02424",
    color: "#fff",
    fontSize: "14px",
    fontWeight: "800",
    letterSpacing: "0.08em",
    lineHeight: "22px",
  });
  return badge;
}

function syncBadge() {
  for (const doc of steamDocuments()) {
    if (!state.streaming) {
      doc.querySelectorAll("." + BADGE_CLASS).forEach((badge) => badge.remove());
      continue;
    }
    for (const header of doc.querySelectorAll("#header.GamepadMode")) {
      if (header.querySelector("." + BADGE_CLASS)) continue;
      // The full header has a growing search field before the action buttons.
      const firstAction = header.querySelector(':scope > [role="link"], :scope > [role="button"]');
      header.insertBefore(createBadge(doc), firstAction ?? header.firstElementChild);
    }
  }
}

const TOAST_MS = 2000;
const SCREEN_READER = "accessibility_screen_reader_enabled";

interface ObservableSettings {
  intercept_(fn: (change: SettingChange) => SettingChange | null): () => void;
}
declare const settingsStore: {
  clientSettings: Record<symbol, ObservableSettings>;
  GetClientSetting(name: string): [boolean, (value: boolean) => Promise<unknown>];
};
interface SettingChange {
  name: string;
  newValue: unknown;
}

// Steam handles Quick Access + View natively. Intercept its MobX update before
// the footer renders the screen reader alert, then re-arm the native binding.
function watchChord() {
  const settings = settingsStore.clientSettings;
  const mobx = Object.getOwnPropertySymbols(settings).find((key) => key.description === "mobx administration");
  if (!mobx) throw new Error("Steam client settings are not observable");

  const [enabled, setEnabled] = settingsStore.GetClientSetting(SCREEN_READER);
  let armed = !enabled;
  const reset = () => setEnabled(false).catch((error) => {
    armed = true;
    console.error("game-stream: reset shortcut", error);
  });
  if (enabled) void reset();

  return settings[mobx].intercept_((change) => {
    if (change.name !== SCREEN_READER) return change;
    if (!change.newValue) {
      armed = true;
      return change;
    }
    if (armed) {
      armed = false;
      // Let SteamOS Manager finish starting the placeholder before stopping it.
      setTimeout(reset, 150);
      void toggleFromChord();
    }
    return null;
  });
}

async function toggleFromChord() {
  let message = "Stream toggle failed";
  try {
    const next = await toggleStreaming();
    update(next);
    const resolution = RESOLUTIONS.find((r) => r.value === next.resolution)?.label ?? next.resolution;
    message = next.streaming ? `Stream started · ${resolution} · ${next.fps} FPS` : "Stream stopped";
  } catch (error) {
    console.error("game-stream: toggle", error);
    void refresh();
  }
  toaster.toast({ title: "Game Stream", body: message, icon: <Icon />, duration: TOAST_MS, expiration: TOAST_MS });
}

function Icon() {
  return (
    <svg viewBox="0 0 24 24" width="1em" height="1em" fill="currentColor">
      <path d="M12 10a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm-4.24-1.76-1.42-1.42a7.5 7.5 0 0 0 0 10.36l1.42-1.42a5.5 5.5 0 0 1 0-7.52zm8.48 0a5.5 5.5 0 0 1 0 7.52l1.42 1.42a7.5 7.5 0 0 0 0-10.36l-1.42 1.42zM4.93 5.4 3.51 4a10.5 10.5 0 0 0 0 16l1.42-1.4a8.5 8.5 0 0 1 0-13.2zm14.14 0a8.5 8.5 0 0 1 0 13.2L20.49 20a10.5 10.5 0 0 0 0-16l-1.42 1.4z" />
    </svg>
  );
}

interface NotchSliderProps<T> {
  label: string;
  notches: Notch<T>[];
  value: T;
  bottomSeparator?: "standard" | "thick" | "none";
  onChange: (value: T) => void;
}

function NotchSlider<T>({ label, notches, value, bottomSeparator, onChange }: NotchSliderProps<T>) {
  const index = Math.max(
    0,
    notches.findIndex((n) => n.value === value),
  );
  return (
    <SliderField
      label={label}
      value={index}
      min={0}
      max={notches.length - 1}
      step={1}
      notchCount={notches.length}
      notchLabels={notches.map((n, i) => ({ notchIndex: i, label: n.label, value: i }))}
      notchTicksVisible={false}
      showValue={false}
      bottomSeparator={bottomSeparator}
      onChange={(i) => onChange(notches[i].value)}
    />
  );
}

function Content() {
  const [current, setCurrent] = useState(state);
  const [busy, setBusy] = useState(false);
  const settingsTimer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  // settings picked on the sliders but not applied yet, kept over background refreshes
  const pending = useRef<Settings | null>(null);

  useEffect(() => {
    const listener = (next: State) => setCurrent({ ...next, ...pending.current });
    listeners.add(listener);
    refresh();
    return () => {
      listeners.delete(listener);
      clearTimeout(settingsTimer.current);
    };
  }, []);

  const toggle = async (enabled: boolean) => {
    setBusy(true);
    setCurrent({ ...state, ...pending.current, streaming: enabled });
    try {
      update(await setStreaming(enabled));
    } finally {
      setBusy(false);
    }
  };

  // sliders move through intermediate notches, only apply (and restart capture) once they settle
  const changeSettings = (patch: Partial<Settings>) => {
    const next: Settings = { resolution: state.resolution, fps: state.fps, ...pending.current, ...patch };
    pending.current = next;
    setCurrent({ ...state, ...next });
    clearTimeout(settingsTimer.current);
    settingsTimer.current = setTimeout(() => {
      setSettings(next.resolution, next.fps).then((applied) => {
        pending.current = null;
        update(applied);
      });
    }, 600);
  };

  return (
    <PanelSection>
      <PanelSectionRow>
        <ToggleField
          label="Streaming"
          description={current.streaming ? "Live" : "Off"}
          checked={current.streaming}
          disabled={busy}
          onChange={toggle}
        />
      </PanelSectionRow>
      <PanelSectionRow>
        <NotchSlider
          label="Resolution"
          notches={RESOLUTIONS}
          value={current.resolution}
          onChange={(resolution) => changeSettings({ resolution })}
        />
      </PanelSectionRow>
      <PanelSectionRow>
        <NotchSlider
          label="Maximum framerate"
          notches={FRAMERATES}
          value={current.fps}
          bottomSeparator="none"
          onChange={(fps) => changeSettings({ fps })}
        />
      </PanelSectionRow>
    </PanelSection>
  );
}

export default definePlugin(() => {
  let unwatchChord: (() => void) | undefined;
  try {
    unwatchChord = watchChord();
  } catch (error) {
    console.error("game-stream: shortcut unavailable", error);
  }
  refresh();
  const timer = setInterval(refresh, 2000);
  // quick, so the badge is there as soon as a header (re)appears, e.g. when opening Quick Access
  const badgeTimer = setInterval(() => {
    try {
      syncBadge();
    } catch (e) {
      console.error("game-stream: badge", e);
    }
  }, 500);

  return {
    name: "Game Stream",
    titleView: <div className={staticClasses.Title}>Game Stream</div>,
    content: <Content />,
    icon: <Icon />,
    onDismount() {
      clearInterval(timer);
      clearInterval(badgeTimer);
      unwatchChord?.();
      state = { ...state, streaming: false };
      syncBadge();
    },
  };
});
