// 상패 이미지 만들기: 배경·트로피 그림(public/plaque)은 그대로 쓰고, 이름·기록·날짜는 정확한 글자로 얹어요.
// 피드용 1080×1350, 스토리용 1080×1920 PNG. (AI로 새로 그리지 않아요)
export const STREAK_TIERS = [7, 14, 21, 30, 50, 100];
const PROP = n => (n >= 50 ? "grand" : n >= 21 ? "cup" : "medal");
const FONT = "SeoulNamsanM, 'Noto Sans KR', sans-serif";

const loadImg = src => new Promise((res, rej) => { const im = new Image(); im.onload = () => res(im); im.onerror = () => rej(new Error("asset " + src)); im.src = src; });
const cache = new Map();
const asset = src => { if (!cache.has(src)) cache.set(src, loadImg(src).catch(e => { cache.delete(src); throw e; })); return cache.get(src); };

// 글자가 폭을 넘으면 줄여서 맞춰요 (긴 이름 대응)
function fit(ctx, text, size, maxW, weight = "") {
  let s = size;
  for (; s > 20; s -= 2) { ctx.font = `${weight}${s}px ${FONT}`; if (ctx.measureText(text).width <= maxW) break; }
  return s;
}
function bold(ctx, text, x, y, fill, size, width = 0.03) { // 굵은 글씨 흉내 (폰트가 한 가지 굵기라서)
  ctx.lineJoin = "round"; ctx.lineWidth = size * width; ctx.strokeStyle = fill; ctx.fillStyle = fill;
  ctx.strokeText(text, x, y); ctx.fillText(text, x, y);
}

const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const mix = (h, t, k) => "#" + hex(h).map((v, i) => Math.round(v + (t[i] - v) * k).toString(16).padStart(2, "0")).join("");
export async function renderStreakPlaque({ n, name, date, format = "feed", demo = false, combo = false, color = "" }) {
  const W = 1080, H = format === "story" ? 1920 : 1350;
  try { await Promise.all([document.fonts.load(`40px SeoulNamsanM`), document.fonts.load(`40px 'Noto Sans KR'`)]); } catch { /* 폰트 준비 실패 시 기본 글꼴로 */ }
  const [bg, prop] = await Promise.all([asset(`/plaque/${format === "story" ? "story_bg" : "feed_bg"}.webp`), asset(`/plaque/${PROP(n)}.webp`)]);
  const cv = document.createElement("canvas"); cv.width = W; cv.height = H;
  const ctx = cv.getContext("2d");
  ctx.drawImage(bg, 0, 0, W, H);
  ctx.textAlign = "center"; ctx.textBaseline = "alphabetic";

  const L = format === "story"
    ? { propTop: 350, propH: 520, numY: 1140, numS: 270, lblY: 1228, lblS: 62, nameY: 1350, nameS: 112, dateY: 1425, dateS: 40, cheerY: 1500 }
    : { propTop: 290, propH: 440, numY: 945, numS: 225, lblY: 1015, lblS: 52, nameY: 1112, nameS: 94, dateY: 1168, dateS: 36, cheerY: 1210 };

  // 트로피 (글로우 + 그림)
  const ph = L.propH, pw = Math.round(prop.width * (ph / prop.height));
  const px = (W - pw) / 2;
  const glow = ctx.createRadialGradient(W / 2, L.propTop + ph / 2, 20, W / 2, L.propTop + ph / 2, ph * 0.85);
  glow.addColorStop(0, "rgba(255,214,102,0.32)"); glow.addColorStop(1, "rgba(255,214,102,0)");
  ctx.fillStyle = glow; ctx.fillRect(0, L.propTop - 120, W, ph + 240);
  ctx.drawImage(prop, px, L.propTop, pw, ph);

  // 숫자 (가장 크게)
  const num = String(n);
  ctx.font = `${L.numS}px ${FONT}`;
  const nw = ctx.measureText(num).width; const unitS = Math.round(L.numS * 0.4);
  ctx.font = `${unitS}px ${FONT}`; const uw = ctx.measureText("일").width;
  const startX = W / 2 - (nw + uw + 10) / 2;
  const g = ctx.createLinearGradient(0, L.numY - L.numS, 0, L.numY);
  if (combo && color) { g.addColorStop(0, mix(color, [255, 255, 255], 0.5)); g.addColorStop(0.5, color); g.addColorStop(1, mix(color, [0, 0, 0], 0.25)); }
  else { g.addColorStop(0, "#FFE9A6"); g.addColorStop(0.5, "#F2C94C"); g.addColorStop(1, "#C99A2E"); }
  ctx.textAlign = "left"; ctx.shadowColor = combo && color ? color + "99" : "rgba(255,200,80,0.55)"; ctx.shadowBlur = 36;
  ctx.font = `${L.numS}px ${FONT}`; bold(ctx, num, startX, L.numY, g, L.numS, 0.035);
  ctx.shadowBlur = 0; ctx.font = `${unitS}px ${FONT}`; bold(ctx, "일", startX + nw + 10, L.numY, combo && color ? color : "#F2C94C", unitS, 0.03);
  ctx.textAlign = "center";

  ctx.font = `${L.lblS}px ${FONT}`; bold(ctx, combo ? "연속 작도 COMBO!" : "연속 작도", W / 2, L.lblY, "#FAF6E9", L.lblS, 0.03);

  // 이름 (숫자 다음으로 크게)
  const nameS = fit(ctx, name, L.nameS, 880); ctx.font = `${nameS}px ${FONT}`; bold(ctx, name, W / 2, L.nameY, "#FFFFFF", nameS, 0.03);
  // 구분선
  ctx.strokeStyle = "rgba(212,175,55,0.7)"; ctx.lineWidth = 2;
  const ly = L.nameY + 26; ctx.beginPath(); ctx.moveTo(W / 2 - 150, ly); ctx.lineTo(W / 2 + 150, ly); ctx.stroke();
  // 달성일
  ctx.font = `${L.dateS}px ${FONT}`; ctx.fillStyle = "#C9D6F5"; ctx.fillText(combo ? `${date.replace(/-/g, ".")} 기준 · 진행 중` : `${date.replace(/-/g, ".")} 달성`, W / 2, L.dateY + 20);
  // 응원 문구
  ctx.font = `${Math.round(L.dateS * 0.95)}px ${FONT}`; ctx.fillStyle = "#E7C65A"; ctx.fillText("하루 한 장, 합격에 한 걸음", W / 2, L.cheerY + 40);

  if (demo) { // 디자인 예시 표시 (실제 기록이 아니에요)
    ctx.save(); ctx.fillStyle = "rgba(220,38,38,0.92)"; ctx.fillRect(0, 0, 330, 70);
    ctx.fillStyle = "#fff"; ctx.textAlign = "left"; ctx.font = `34px ${FONT}`; ctx.fillText("디자인 예시 · 실제 기록 아님", 18, 46); ctx.restore();
  }
  return cv;
}

export const canvasToBlob = cv => new Promise((res, rej) => cv.toBlob(b => (b ? res(b) : rej(new Error("png"))), "image/png"));
export const plaqueFileName = ({ n, date, format, combo }) => `${combo ? "작도콤보" : "작도상"}_연속${n}일_${String(date).replace(/-/g, "")}_${format === "story" ? "스토리" : "피드"}.png`;

// 날짜 목록 → 연속 기록 계산 (주어진 날짜는 'YYYY-MM-DD', 한국 기준 하루는 서버가 이미 새벽 5시 기준으로 저장)
const dayNum = ds => Math.round(Date.parse(ds + "T00:00:00Z") / 86400000);
const numDay = n => new Date(n * 86400000).toISOString().slice(0, 10);
export function streakInfo(days, today) {
  const ds = [...new Set(days)].sort(); const runs = [];
  for (const d of ds) { const n = dayNum(d); const r = runs[runs.length - 1]; if (r && dayNum(r[r.length - 1]) + 1 === n) r.push(d); else runs.push([d]); }
  const best = runs.reduce((m, r) => Math.max(m, r.length), 0);
  const last = runs[runs.length - 1];
  const cur = last && dayNum(today) - dayNum(last[last.length - 1]) <= 1 ? last.length : 0;
  const got = {}; // 단계별 처음 달성한 날짜
  for (const T of STREAK_TIERS) for (const r of runs) if (r.length >= T) { const d = r[T - 1]; if (!got[T] || d < got[T]) got[T] = d; }
  return { cur, best, got, total: ds.length, numDay, dayNum };
}

// ── 순위상 (주간 작도왕 · 자습실 공부왕): 1위 금 · 2위 은 · 3위 동 ──
const RANK_STYLE = {
  1: { prop: "rank_gold", g: ["#FFE9A6", "#F2C94C", "#C99A2E"], glow: "255,214,102" },
  2: { prop: "rank_silver", g: ["#FFFFFF", "#D5D9E0", "#9AA3B2"], glow: "210,220,240" },
  3: { prop: "rank_bronze", g: ["#FFD9B0", "#E0A872", "#A9692F"], glow: "230,160,100" },
};
export async function renderRankPlaque({ title, rank, joint, statLabel, statValue, name, period, note, format = "feed", demo = false }) {
  const W = 1080, H = format === "story" ? 1920 : 1350, st = RANK_STYLE[rank] || RANK_STYLE[3];
  try { await Promise.all([document.fonts.load(`40px SeoulNamsanM`), document.fonts.load(`40px 'Noto Sans KR'`)]); } catch { /* 기본 글꼴 */ }
  const [bg, prop] = await Promise.all([asset(`/plaque/${format === "story" ? "story_bg" : "feed_bg"}.webp`), asset(`/plaque/${st.prop}.webp`)]);
  const cv = document.createElement("canvas"); cv.width = W; cv.height = H;
  const ctx = cv.getContext("2d"); ctx.drawImage(bg, 0, 0, W, H); ctx.textAlign = "center"; ctx.textBaseline = "alphabetic";
  const L = format === "story"
    ? { titleY: 440, titleS: 72, propTop: 480, propH: 440, rankY: 1160, rankS: 250, statY: 1255, statS: 62, nameY: 1385, nameS: 108, perY: 1465, perS: 40, noteY: 1515, cheerY: 1575 }
    : { titleY: 345, titleS: 62, propTop: 375, propH: 400, rankY: 950, rankS: 205, statY: 1030, statS: 54, nameY: 1128, nameS: 92, perY: 1186, perS: 34, noteY: 1226, cheerY: 1268 };
  ctx.font = `${L.titleS}px ${FONT}`; bold(ctx, title, W / 2, L.titleY, "#FAF6E9", L.titleS, 0.03);
  const ph = L.propH, pw = Math.round(prop.width * (ph / prop.height)), px = (W - pw) / 2;
  const glow = ctx.createRadialGradient(W / 2, L.propTop + ph / 2, 20, W / 2, L.propTop + ph / 2, ph * 0.85);
  glow.addColorStop(0, `rgba(${st.glow},0.30)`); glow.addColorStop(1, `rgba(${st.glow},0)`);
  ctx.fillStyle = glow; ctx.fillRect(0, L.propTop - 100, W, ph + 200);
  ctx.save(); // 메달 리본 윗부분이 잘려 있어서 부드럽게 사라지게 해요
  const off = document.createElement("canvas"); off.width = pw; off.height = ph; const oc = off.getContext("2d");
  oc.drawImage(prop, 0, 0, pw, ph); oc.globalCompositeOperation = "destination-in";
  const mk = oc.createLinearGradient(0, 0, 0, ph); mk.addColorStop(0, "rgba(0,0,0,0)"); mk.addColorStop(0.16, "rgba(0,0,0,1)"); mk.addColorStop(1, "rgba(0,0,0,1)");
  oc.fillStyle = mk; oc.fillRect(0, 0, pw, ph);
  ctx.drawImage(off, px, L.propTop); ctx.restore();
  // 순위 (가장 크게)
  const txt = joint ? `공동 ${rank}위` : `${rank}위`;
  const rs = joint ? Math.round(L.rankS * 0.82) : L.rankS;
  const g = ctx.createLinearGradient(0, L.rankY - rs, 0, L.rankY); g.addColorStop(0, st.g[0]); g.addColorStop(0.5, st.g[1]); g.addColorStop(1, st.g[2]);
  ctx.shadowColor = `rgba(${st.glow},0.5)`; ctx.shadowBlur = 34; ctx.font = `${rs}px ${FONT}`; bold(ctx, txt, W / 2, L.rankY, g, rs, 0.035); ctx.shadowBlur = 0;
  const stat = `${statLabel} ${statValue}`; const ss = fit(ctx, stat, L.statS, 900); ctx.font = `${ss}px ${FONT}`; bold(ctx, stat, W / 2, L.statY, "#FAF6E9", ss, 0.03);
  const nameS = fit(ctx, name, L.nameS, 880); ctx.font = `${nameS}px ${FONT}`; bold(ctx, name, W / 2, L.nameY, "#FFFFFF", nameS, 0.03);
  ctx.strokeStyle = "rgba(212,175,55,0.7)"; ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(W / 2 - 150, L.nameY + 24); ctx.lineTo(W / 2 + 150, L.nameY + 24); ctx.stroke();
  ctx.font = `${L.perS}px ${FONT}`; ctx.fillStyle = "#C9D6F5"; ctx.fillText(period, W / 2, L.perY + 22);
  if (note) { ctx.font = `${Math.round(L.perS * 0.82)}px ${FONT}`; ctx.fillStyle = "#F5B66B"; ctx.fillText(note, W / 2, L.noteY + 22); }
  ctx.font = `${Math.round(L.perS * 0.95)}px ${FONT}`; ctx.fillStyle = "#E7C65A"; ctx.fillText("하루 한 장, 합격에 한 걸음", W / 2, L.cheerY + 22);
  if (demo) { ctx.save(); ctx.fillStyle = "rgba(220,38,38,0.92)"; ctx.fillRect(0, 0, 330, 70); ctx.fillStyle = "#fff"; ctx.textAlign = "left"; ctx.font = `34px ${FONT}`; ctx.fillText("디자인 예시 · 실제 기록 아님", 18, 46); ctx.restore(); }
  return cv;
}
export const rankFileName = ({ title, rank, joint, date, format }) => `${String(title).replace(/\s/g, "")}_${joint ? "공동" : ""}${rank}위_${String(date).replace(/-/g, "")}_${format === "story" ? "스토리" : "피드"}.png`;
