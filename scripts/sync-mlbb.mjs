const API = "https://mpl.mlbbhub.com/api/v2";
const regions = ["id", "ph", "my", "mm"];
const names = { id:"MPL Indonesia", ph:"MPL Philippines", my:"MPL Malaysia", mm:"MSL Myanmar" };
const now = new Date();
const out = [];
const sources = [];
const errors = [];

async function get(url) {
  const response = await fetch(url, { headers: { "accept":"application/json", "user-agent":"NEXORA-MLBB-Match-Center/1.0" } });
  if (!response.ok) throw new Error(`${response.status} ${url}`);
  return response.json();
}
const teamName = (team) => team?.name || team?.label || "TBD";
const statusTr = (status) => status === "live" ? "CANLI" : status === "completed" ? "TAMAMLANDI" : "YAKLAŞIYOR";

for (const region of regions) {
  try {
    const payload = await get(`${API}/regions/${region}/seasons/current/matches`);
    sources.push({ name:names[region], source:payload.meta?.source || [], updatedAt:payload.meta?.updatedAt || null, credit:payload.meta?.credit || null });
    for (const m of payload.data || []) {
      const date = m.localDate || (m.scheduledAt ? m.scheduledAt.slice(0,10) : "");
      if (!date) continue;
      out.push({
        id:`mpl-${region}-${m.id}`, providerId:m.id, region,
        tournament:`${names[region]} · Season ${m.season}`,
        blueTeam:teamName(m.teamA), redTeam:teamName(m.teamB),
        score:m.scoreA == null && m.scoreB == null ? "VS" : `${m.scoreA ?? 0} - ${m.scoreB ?? 0}`,
        status:statusTr(m.status), date, time:m.localTime || "",
        format:`BO${m.bestOf || 3}`, sourceUrl:"https://mpl.mlbbhub.com/",
        detailUrl:`${API}/matches/${encodeURIComponent(m.id)}`,
        provider:"MPL Hub", credit:payload.meta?.credit || null
      });
    }
  } catch (error) { errors.push({source:names[region],message:String(error)}); }
}

try {
  const event = await get(`${API}/events/m8`);
  sources.push({ name:"M8 World Championship", source:["mlbbhub","Liquipedia"], updatedAt:null, credit:null });
  for (const m of event.matches || []) {
    const date = m.day || "";
    if (!date) continue;
    const stage = ({ "wild-card-groups":"M8 Wild Card · Gruplar", "wild-card-bracket":"M8 Wild Card · Eleme", swiss:"M8 Main Stage · Swiss", knockout:"M8 Main Stage · Playoff", "grand-final":"M8 Büyük Final" })[m.stage] || "M8";
    out.push({
      id:`m8-${m.id}`, providerId:m.id, region:"m8",
      tournament:stage, blueTeam:m.team_a || "TBD", redTeam:m.team_b || "TBD",
      score:m.score_a == null && m.score_b == null ? "VS" : `${m.score_a ?? 0} - ${m.score_b ?? 0}`,
      status:m.completed ? "TAMAMLANDI" : "YAKLAŞIYOR",
      date, time:"", format:m.best_of ? `BO${m.best_of}` : "M8",
      sourceUrl:event.source_url || "https://mlbbesports.com/",
      detailUrl:"", provider:"M8 event feed", credit:"M8 schedule/results via MPL Hub event feed"
    });
  }
} catch (error) { errors.push({source:"M8",message:String(error)}); }


/*
 * Pull player/game statistics in the server-side workflow. The public site
 * is hosted on GitHub Pages, so browser-side requests to the provider API
 * can be blocked by cross-origin restrictions.
 */
const detailCandidates = out
  .filter(match => match.detailUrl && (match.status === "TAMAMLANDI" || match.status === "CANLI"))
  .sort((a,b) => b.date.localeCompare(a.date) || b.time.localeCompare(a.time))
  .slice(0, 10);
await Promise.all(detailCandidates.map(async match => {
  try {
    const payload = await get(match.detailUrl);
    const detail = payload.data || payload;
    const games = Array.isArray(detail.games) ? detail.games : [];
    const rows = [];
    for (const game of games) {
      for (const player of (game.players || [])) {
        rows.push([
          player.team?.name || "—",
          player.player?.name || "—",
          player.kills ?? "—",
          player.deaths ?? "—",
          player.assists ?? "—",
          player.gold ?? "—",
          player.mvp ? "MVP" : "—"
        ].join(" | "));
      }
    }
    if (rows.length) match.playerStats = rows.join("\\n");
  } catch (error) {
    // A missing detail endpoint must not break the fixture feed.
    console.log(`No player stats for ${match.id}: ${String(error)}`);
  }
}));

const cutoffDate = new Date(now.getTime() - 60 * 86400000).toISOString().slice(0,10);
for (let i = out.length - 1; i >= 0; i--) if (out[i].date < cutoffDate) out.splice(i,1);
out.sort((a,b) => a.date.localeCompare(b.date) || a.time.localeCompare(b.time));
const data = {
  generatedAt:now.toISOString(),
  refreshMinutes:5,
  scope:["MLBB only","MPL Indonesia","MPL Philippines","MPL Malaysia","MSL Myanmar","M8 Wild Card","M8 Main Stage"],
  turkey:{ name:"MTC Türkiye", status:"MTC Season 8 ended on 2026-11-07; the next season fixture list is not yet available in the connected feed.", source:"https://liquipedia.net/mobilelegends/MTC_Turkiye_Championship/Season_8" },
  sources, errors, matches:out
};
const fs = await import("node:fs/promises");
await fs.mkdir("data",{recursive:true});
let previous = null;
try { previous = JSON.parse(await fs.readFile("data/mlbb-matches.json","utf8")); } catch {}
if (out.length === 0 && previous?.matches?.length) {
  console.log("No fixtures in the current source window; keeping the last known match archive.");
} else if (previous && JSON.stringify(previous.matches) === JSON.stringify(data.matches) && JSON.stringify(previous.sources) === JSON.stringify(data.sources) && JSON.stringify(previous.turkey) === JSON.stringify(data.turkey)) {
  console.log("No match data changes; keeping the existing sync timestamp.");
} else {
  await fs.writeFile("data/mlbb-matches.json", JSON.stringify(data,null,2)+"\n");
  console.log(`Wrote ${out.length} matches; ${errors.length} source errors.`);
}
