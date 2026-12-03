// Трейлер CivCity v3 для издателей (1920×1080): город, как в него играют (с интерфейсом), жизнь горожан,
// кульминация «Построй свой Рим», Легион — форт и бой, вечер и заставка.
// Кино-кадры сняты godot/scripts/promo_cam.gd, кадры с интерфейсом — godot/scripts/trailer_ui.gd (public2/shots3).
// Музыка та же, что в v2: Григ, «Утро» (запись Musopen Symphony — общественное достояние), с начала до затихания.
// Рендер: bash promo/build_v3.sh
import React from "react";
import { AbsoluteFill, Audio, continueRender, delayRender, Easing, Img, interpolate, OffthreadVideo, Sequence, staticFile, useCurrentFrame, useVideoConfig } from "remotion";

const FPS = 30;
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const soft = Easing.bezier(0.33, 0, 0.2, 1);
const s2f = (s: number) => Math.round(s * FPS);

const FONT_TITLE = "CivPhilosopher";
const FONT_BODY = "CivAlegreya";
if (typeof window !== "undefined" && typeof FontFace !== "undefined") {
  const h = delayRender("game fonts v3");
  const faces = [
    new FontFace(FONT_TITLE, `url(${staticFile("fonts/Philosopher-Bold.ttf")})`, { weight: "700" }),
    new FontFace(FONT_BODY, `url(${staticFile("fonts/AlegreyaSans-Medium.ttf")})`, { weight: "500" }),
    new FontFace(FONT_BODY, `url(${staticFile("fonts/AlegreyaSans-Bold.ttf")})`, { weight: "700" }),
  ];
  Promise.all(faces.map((f) => f.load().then((ff) => (document.fonts as unknown as { add: (x: FontFace) => void }).add(ff)))).then(() => continueRender(h), () => continueRender(h));
}

// ---------- монтажный лист ----------
// ui — кадр с интерфейсом: без наезда камеры, без пылинок и тёплой дымки (интерфейс остаётся чётким)
type Shot = { from: number; to: number; src: string; at: number; rate?: number; zoom?: [number, number]; look?: string; ui?: boolean; endcard?: boolean };
type Line = { text: string; gold?: string };
type Cap = { from: number; to: number; lines: Line[]; big?: boolean; sub?: string; top?: boolean };

const FRAMES = s2f(78.6);
const END_FROM = 73.6;
const NIGHT_FROM = 69.0;

const SHOTS: Shot[] = [
  { from: 0.0, to: 6.0, src: "arrival", at: 0.4, zoom: [1.0, 1.03] },
  { from: 6.0, to: 10.5, src: "street", at: 1.8 },
  { from: 10.5, to: 21.0, src: "ui_build", at: 0.35, rate: 1.35, ui: true },
  { from: 21.0, to: 25.5, src: "grow", at: 0.3, zoom: [1.0, 1.035] },
  { from: 25.5, to: 31.5, src: "ui_card", at: 0.3, rate: 1.3, ui: true },
  { from: 31.5, to: 36.5, src: "ui_research", at: 0.8, rate: 1.4, ui: true },
  { from: 36.5, to: 40.0, src: "market", at: 1.5 },
  { from: 40.0, to: 42.9, src: "cat", at: 0.7, zoom: [1.0, 1.04] },
  { from: 42.9, to: 47.0, src: "arena_fight", at: 1.0 },
  { from: 47.0, to: 57.0, src: "pullback", at: 0.0, zoom: [1.0, 1.02] },
  { from: 57.0, to: 63.0, src: "ui_fort", at: 0.5, rate: 1.25, ui: true },
  { from: 63.0, to: 68.8, src: "ui_battle", at: 1.5, ui: true },
  { from: 68.8, to: 72.2, src: "dusk", at: 4.0, look: "brightness(1.04)" },
  { from: 72.2, to: 78.6, src: "night", at: 0.5, look: "brightness(1.12) saturate(1.05)", endcard: true },
];

const CAPS: Cap[] = [
  { from: 1.4, to: 5.6, lines: [{ text: "Новые жители" }, { text: "уже в пути.", gold: "в пути." }] },
  { from: 11.2, to: 15.6, top: true, lines: [{ text: "Проложи улицу —" }, { text: "дома встанут сами.", gold: "встанут сами." }] },
  { from: 21.6, to: 25.2, lines: [{ text: "Дом за домом —" }, { text: "город растёт.", gold: "растёт." }] },
  { from: 26.0, to: 30.6, top: true, lines: [{ text: "У каждой семьи —" }, { text: "свои заботы.", gold: "заботы." }] },
  { from: 32.0, to: 36.0, top: true, lines: [{ text: "Открывай новое.", gold: "новое." }] },
  { from: 37.0, to: 39.8, lines: [{ text: "Каждый житель" }, { text: "живёт своей жизнью.", gold: "своей жизнью." }] },
  { from: 40.4, to: 42.8, lines: [{ text: "И кошкам" }, { text: "здесь хорошо.", gold: "хорошо." }] },
  { from: 43.5, to: 46.8, lines: [{ text: "Зрелища —" }, { text: "для всего города.", gold: "для всего города." }] },
  { from: 48.2, to: 56.4, big: true, lines: [{ text: "Построй свой Рим.", gold: "Рим." }], sub: "Уютный градостроитель про Древний Рим" },
  { from: 57.6, to: 62.6, top: true, lines: [{ text: "Собери свой", }, { text: "Легион.", gold: "Легион." }] },
  { from: 63.6, to: 68.4, lines: [{ text: "…и веди его", }, { text: "в бой.", gold: "в бой." }] },
  { from: 69.2, to: 72.0, lines: [{ text: "В окнах" }, { text: "зажигается свет.", gold: "свет." }] },
];

const XF = 24; // наплыв — 0,8 с

// ---------- кадр ----------
const ShotView: React.FC<Shot & { dur: number; first: boolean; endAt: number }> = ({ src, at, rate = 1, zoom, look, ui, dur, first, endcard, endAt }) => {
  const frame = useCurrentFrame();
  const fade = interpolate(frame, [0, first ? 36 : XF], [0, 1], { ...clamp, easing: soft });
  const z = zoom || (ui ? [1.0, 1.0] : [1.0, 1.03]);
  const scale = interpolate(frame, [0, dur], z, { ...clamp, easing: soft });
  const e = endcard ? interpolate(frame, [endAt, endAt + 45], [0, 1], { ...clamp, easing: soft }) : 0;
  const filter = [look || "", e > 0 ? `blur(${(e * 12).toFixed(2)}px)` : ""].join(" ").trim() || undefined;
  return (
    <AbsoluteFill style={{ opacity: fade, overflow: "hidden" }}>
      <AbsoluteFill style={{ transform: `scale(${scale * (1 + e * 0.04)})`, filter }}>
        <OffthreadVideo src={staticFile(`shots3/${src}.mp4`)} trimBefore={s2f(at)} playbackRate={rate} muted style={{ width: "100%", height: "100%", objectFit: "cover" }} />
      </AbsoluteFill>
      {e > 0 ? <AbsoluteFill style={{ background: `rgba(14,9,5,${0.45 * e})` }} /> : null}
    </AbsoluteFill>
  );
};

// доля «кадра с интерфейсом» в этот момент (0…1, с мягкими краями) — чтобы приглушить дымку и пылинки
const uiAmount = (f: number) => {
  let a = 0;
  for (const s of SHOTS) {
    if (!s.ui) continue;
    const v = Math.min(interpolate(f, [s2f(s.from) - 12, s2f(s.from) + 12], [0, 1], clamp), interpolate(f, [s2f(s.to) - 12, s2f(s.to) + 12], [1, 0], clamp));
    a = Math.max(a, v);
  }
  return a;
};

// ---------- подписи ----------
const Caption: React.FC<Cap & { dur: number }> = ({ lines, dur, big, sub, top }) => {
  const frame = useCurrentFrame();
  const { width } = useVideoConfig();
  const k = width / 2560;
  const out = interpolate(frame, [dur - 24, dur - 4], [1, 0], { ...clamp, easing: soft });
  const size = (big ? 150 : top ? 88 : 96) * k;
  const stagger = big ? 16 : 10;
  const subP = interpolate(frame, [26 + lines.length * stagger, 56 + lines.length * stagger], [0, 1], { ...clamp, easing: soft });
  const pos: React.CSSProperties = big ? { justifyContent: "center" } : top ? { justifyContent: "flex-start", paddingTop: 190 * k } : { justifyContent: "flex-end", paddingBottom: 150 * k };
  const scrim = big
    ? "radial-gradient(ellipse 58% 36% at 50% 50%, rgba(20,12,6,0.52), transparent 78%)"
    : top
      ? "radial-gradient(ellipse 40% 22% at 50% 19%, rgba(20,12,6,0.55), transparent 80%)"
      : "radial-gradient(ellipse 52% 30% at 50% 84%, rgba(20,12,6,0.5), transparent 78%)";
  return (
    <AbsoluteFill style={{ opacity: out }}>
      <AbsoluteFill style={{ background: scrim, opacity: interpolate(frame, [0, 20], [0, 1], { ...clamp, easing: soft }) }} />
      <AbsoluteFill style={{ alignItems: "center", ...pos }}>
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 2 * k, padding: `0 ${70 * k}px`, textAlign: "center" }}>
          {lines.map((ln, i) => {
            const p = interpolate(frame, [10 + i * stagger, 10 + i * stagger + 26], [0, 1], { ...clamp, easing: soft });
            const parts = ln.gold ? ln.text.split(ln.gold) : [ln.text];
            return (
              <div key={i} style={{ fontFamily: FONT_TITLE, fontWeight: 700, fontSize: size, lineHeight: 1.12, letterSpacing: "0.005em", color: "#fffaf0",
                opacity: p, filter: `blur(${(1 - p) * 10 * k}px)`, transform: `translateY(${(1 - p) * 18 * k}px)`, textShadow: `0 ${3 * k}px ${26 * k}px rgba(30,18,8,0.7)` }}>
                {parts[0]}{ln.gold ? <span style={{ color: "#f6cf74", textShadow: `0 0 ${32 * k}px rgba(246,207,116,0.45), 0 ${3 * k}px ${24 * k}px rgba(30,18,8,0.6)` }}>{ln.gold}</span> : null}{parts[1] || ""}
              </div>
            );
          })}
          {sub ? (
            <div style={{ marginTop: 18 * k, fontFamily: FONT_BODY, fontWeight: 500, fontSize: 62 * k, letterSpacing: "0.02em", color: "#f3e6cc",
              opacity: subP, filter: `blur(${(1 - subP) * 6 * k}px)`, textShadow: `0 ${2 * k}px ${18 * k}px rgba(30,18,8,0.65)` }}>{sub}</div>
          ) : null}
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// ---------- пылинки днём, светлячки ночью (на кадрах с интерфейсом гаснут) ----------
const rnd = (i: number) => { const x = Math.sin(i * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x); };
const Motes: React.FC = () => {
  const frame = useCurrentFrame();
  const { width, height } = useVideoConfig();
  const k = Math.max(width, height) / 1920;
  const night = interpolate(frame, [s2f(NIGHT_FROM), s2f(NIGHT_FROM) + 90], [0, 1], clamp);
  const hide = 1 - uiAmount(frame);
  return (
    <AbsoluteFill style={{ pointerEvents: "none", mixBlendMode: "screen", opacity: hide }}>
      {Array.from({ length: 30 }, (_, i) => {
        const x0 = rnd(i) * width, y0 = rnd(i + 50) * height, sp = (0.15 + rnd(i + 99) * 0.35) * k, sz = (4 + rnd(i + 7) * 9) * k;
        const x = x0 + Math.sin(frame / (40 + rnd(i + 3) * 40) + i) * 30 * k;
        const y = ((y0 - frame * sp * 2) % height + height) % height;
        const tw = 0.4 + 0.6 * Math.abs(Math.sin(frame / (18 + rnd(i + 11) * 20) + i * 2));
        const col = night > 0.5 ? "rgba(214,240,140,1)" : "rgba(255,226,160,1)";
        return <div key={i} style={{ position: "absolute", left: x, top: y, width: sz, height: sz, borderRadius: "50%", background: col,
          opacity: tw * (0.16 * (1 - night) + 0.5 * night), filter: `blur(${sz * 0.35}px)`, boxShadow: `0 0 ${sz * 2}px ${col}` }} />;
      })}
    </AbsoluteFill>
  );
};

const Grain: React.FC = () => {
  const frame = useCurrentFrame();
  const noise = `url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='220' height='220'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='0.9' numOctaves='2'/%3E%3C/filter%3E%3Crect width='220' height='220' filter='url(%23n)' opacity='0.5'/%3E%3C/svg%3E")`;
  return <AbsoluteFill style={{ pointerEvents: "none", backgroundImage: noise, backgroundSize: "220px",
    backgroundPosition: `${(frame * 7) % 220}px ${(frame * 13) % 220}px`, opacity: 0.035 * (1 - uiAmount(frame)), mixBlendMode: "overlay" }} />;
};

// ---------- финал ----------
// site=false — без адреса сайта (ролик для магазина VK Play: там нельзя звать на другие сайты)
const EndCard: React.FC<{ site?: boolean }> = ({ site = true }) => {
  const frame = useCurrentFrame();
  const { width } = useVideoConfig();
  const k = width / 2560;
  const p = (f0: number, d = 30) => interpolate(frame, [f0, f0 + d], [0, 1], { ...clamp, easing: soft });
  const logo = p(10, 40), a = p(36), b = p(52);
  return (
    <AbsoluteFill style={{ justifyContent: "center", alignItems: "center", paddingBottom: 40 * k }}>
      <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 34 * k }}>
        <Img src={staticFile("logo.png")} style={{ width: 1050 * k, opacity: logo, transform: `scale(${0.94 + 0.06 * logo})`, filter: `blur(${(1 - logo) * 8 * k}px) drop-shadow(0 ${10 * k}px ${40 * k}px rgba(0,0,0,0.5))` }} />
        <div style={{ fontFamily: FONT_TITLE, fontWeight: 700, fontSize: 66 * k, color: "#f6ecd8", textAlign: "center", lineHeight: 1.2,
          opacity: a, filter: `blur(${(1 - a) * 8 * k}px)`, textShadow: `0 ${2 * k}px ${20 * k}px rgba(20,12,6,0.7)` }}>
          Уютный градостроитель про Древний Рим
        </div>
        {site && <div style={{ opacity: b, transform: `translateY(${(1 - b) * 14 * k}px)`, padding: `${20 * k}px ${54 * k}px`, borderRadius: 999,
          background: "linear-gradient(180deg, #fff6e2, #f1dfb8)", boxShadow: `0 ${8 * k}px ${30 * k}px rgba(0,0,0,0.35), inset 0 0 0 ${2 * k}px rgba(185,130,44,0.55)`,
          color: "#3a2412", fontFamily: FONT_BODY, fontWeight: 700, fontSize: 64 * k, letterSpacing: "0.01em" }}>
          Windows и Mac · <span style={{ color: "#9a5b12" }}>civcity.ru</span>
        </div>}
      </div>
    </AbsoluteFill>
  );
};

export const Promo3: React.FC<{ site?: boolean }> = ({ site = true }) => {
  const frame = useCurrentFrame();
  const end = s2f(END_FROM);
  const ui = uiAmount(frame);
  return (
    <AbsoluteFill style={{ background: "#120c08" }}>
      {SHOTS.map((s, i) => {
        const a = Math.max(0, s2f(s.from) - (i === 0 ? 0 : XF / 2));
        const b = Math.min(FRAMES, s2f(s.to) + XF / 2);
        return (
          <Sequence key={i} from={a} durationInFrames={b - a}>
            <ShotView {...s} dur={b - a} first={i === 0} endAt={end - a} />
          </Sequence>
        );
      })}
      <AbsoluteFill style={{ backgroundColor: "#f2b552", mixBlendMode: "soft-light", opacity: 0.1 * (1 - ui), pointerEvents: "none" }} />
      <Motes />
      <AbsoluteFill style={{ background: "radial-gradient(ellipse at 50% 45%, transparent 58%, rgba(25,14,6,0.38) 100%)", opacity: 1 - 0.75 * ui, pointerEvents: "none" }} />
      {CAPS.map((c, i) => {
        const a = s2f(c.from), d = s2f(c.to) - a;
        return <Sequence key={i} from={a} durationInFrames={d}><Caption {...c} dur={d} /></Sequence>;
      })}
      <Sequence from={end} durationInFrames={FRAMES - end}><EndCard site={site} /></Sequence>
      <Grain />
      <AbsoluteFill style={{ background: "#000", pointerEvents: "none",
        opacity: Math.max(interpolate(frame, [0, 24], [1, 0], clamp), interpolate(frame, [FRAMES - 36, FRAMES], [0, 1], clamp)) }} />
      <Audio src={staticFile("music/morning-mood.wav")}
        volume={(f) => interpolate(f, [0, 2, FRAMES - 40, FRAMES], [0, 1, 1, 0], clamp)} />
    </AbsoluteFill>
  );
};

export const PROMO3_FRAMES = FRAMES;
