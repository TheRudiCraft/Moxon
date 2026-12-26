// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Für die Prüfung auf Linux: sucht wie die App und gibt die Treffer als JSON aus. Erst die
// normale Ergebnisseite von DuckDuckGo mit demselben Skript wie auf dem iPhone, sonst Tavily.
// Fragt DuckDuckGo nach einem Menschen, wird das nicht umgangen.
// Aufruf: node suche.mjs "Suchbegriffe" Pfad/zu/Suchtreffer.js
import { readFileSync } from "node:fs";
import { chromium } from "playwright";

const [begriffe, skript] = process.argv.slice(2);

async function duckduckgo() {
  const browser = await chromium.launch();
  try {
    const seite = await browser.newPage({ viewport: { width: 430, height: 900 }, locale: "de-DE" });
    const adresse = new URL("https://duckduckgo.com/");
    adresse.search = new URLSearchParams({ q: begriffe, kl: "de-de", ia: "web" });
    await seite.goto(adresse.href, { waitUntil: "domcontentloaded", timeout: 15000 });
    return await seite.evaluate(`(async () => {${readFileSync(skript, "utf8")}})()`);
  } finally {
    await browser.close();
  }
}

// Ohne Schlüssel bremst Tavily schnell. Dann wartet die Prüfung und fragt noch einmal.
async function tavily() {
  let antwort;
  for (const pause of [0, 20000, 40000]) {
    await new Promise(fertig => setTimeout(fertig, pause));
    antwort = await fetch("https://api.tavily.com/search", {
      method: "POST",
      headers: { "Content-Type": "application/json", "X-Tavily-Access-Mode": "keyless" },
      body: JSON.stringify({ query: begriffe, max_results: 6 }),
    });
    if (antwort.status !== 429) break;
  }
  if (!antwort.ok) throw new Error(`Tavily ${antwort.status}`);
  const { results } = await antwort.json();
  return results.map(t => ({ titel: t.title, adresse: t.url, auszug: t.content }));
}

let treffer;
try {
  const antwort = await duckduckgo();
  if (antwort.stand === "da" || antwort.stand === "nichts") treffer = antwort.treffer;
  else throw new Error(`DuckDuckGo: ${antwort.stand}`);
  console.error("Quelle DuckDuckGo");
} catch (fehler) {
  console.error(`${fehler.message}, nimmt Tavily`);
  treffer = await tavily();
}
console.log(JSON.stringify(treffer));
