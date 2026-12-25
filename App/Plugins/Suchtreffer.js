// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Läuft auf der normalen Ergebnisseite von DuckDuckGo und liest nur Titel, Adresse und Auszug.
// Wartet kurz, bis die Treffer da sind. Fragt DuckDuckGo nach einem Menschen, meldet es das nur.
const pause = ms => new Promise(fertig => setTimeout(fertig, ms));
const gefragt = () =>
  document.querySelector("#challenge-form, .anomaly-modal__modal, [data-testid='anomaly-modal']") !== null;

function treffer() {
  return [...document.querySelectorAll("article[data-testid='result']")].flatMap(kasten => {
    const link = kasten.querySelector("a[data-testid='result-title-a'], h2 a");
    if (!link || !link.href) return [];
    const auszug = kasten.querySelector("[data-result='snippet'], [data-testid='result-snippet']");
    return [{ titel: link.textContent.trim(), adresse: link.href, auszug: auszug ? auszug.textContent.trim() : "" }];
  });
}

for (let versuch = 0; versuch < 30; versuch++) {
  if (gefragt()) return { stand: "mensch", treffer: [] };
  const gefunden = treffer();
  if (gefunden.length > 0) {
    await pause(250);
    return { stand: "da", treffer: treffer().slice(0, 10) };
  }
  if (document.querySelector("[data-testid='no-results-message'], .no-results")) return { stand: "nichts", treffer: [] };
  await pause(200);
}
return { stand: "leer", treffer: [] };
