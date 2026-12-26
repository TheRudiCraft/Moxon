// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Läuft in einer geladenen Internetseite, zusammen mit Readability.js von Mozilla.
// Gibt nur den Haupttext zurück, ohne Menüs, Werbung und Cookie-Hinweise.
const absatz = new Set(
  "P DIV SECTION ARTICLE MAIN HEADER LI TR TABLE UL OL DL DT DD BLOCKQUOTE PRE FIGCAPTION H1 H2 H3 H4 H5 H6".split(" "));
const weg = new Set(
  "SCRIPT STYLE NOSCRIPT TEMPLATE SVG BUTTON FORM INPUT SELECT TEXTAREA IFRAME NAV FOOTER ASIDE CANVAS VIDEO AUDIO DIALOG".split(" "));

function lesen(knoten, teile, sichtbar) {
  for (const kind of knoten.childNodes) {
    if (kind.nodeType === 3) {
      teile.push(kind.nodeValue.replace(/\s+/g, " "));
    } else if (kind.nodeType === 1) {
      const name = kind.nodeName.toUpperCase();
      if (weg.has(name) || kind.getAttribute("aria-hidden") === "true") continue;
      if (sichtbar && kind.checkVisibility && !kind.checkVisibility()) continue;
      if (name === "BR") { teile.push("\n"); continue; }
      const umbruch = absatz.has(name);
      if (umbruch) teile.push("\n");
      if (name === "LI") teile.push("- ");
      lesen(kind, teile, sichtbar);
      if (name === "TD" || name === "TH") teile.push(" | ");
      if (umbruch) teile.push("\n");
    }
  }
}

function text(knoten, sichtbar) {
  const teile = [];
  lesen(knoten, teile, sichtbar);
  return teile.join("").split("\n").map(z => z.replace(/ +/g, " ").trim()).filter(z => z && z !== "-" && z !== "|").join("\n");
}

// Wann die Seite geschrieben oder geändert wurde, so wie sie es selbst angibt. Ausgewertet wird
// das in App/Kern/Webtext.swift.
const geaendert = [], veroeffentlicht = [];
const merken = (liste, wert) => { if (typeof wert === "string" && wert && liste.length < 8) liste.push(wert.slice(0, 40)); };
for (const meta of document.querySelectorAll("meta[content]")) {
  const name = (meta.getAttribute("property") || meta.getAttribute("name") || meta.getAttribute("itemprop") || "").toLowerCase();
  if (/modified|updated_time|lastmod|last-modified/.test(name)) merken(geaendert, meta.content);
  else if (/published|^date$|datepublished|pubdate|dc\.date|article:date/.test(name)) merken(veroeffentlicht, meta.content);
}
function jsonld(knoten, tiefe) {
  if (!knoten || tiefe > 4) return;
  if (Array.isArray(knoten)) { knoten.slice(0, 20).forEach(k => jsonld(k, tiefe + 1)); return; }
  if (typeof knoten !== "object") return;
  merken(geaendert, knoten.dateModified);
  merken(veroeffentlicht, knoten.datePublished);
  jsonld(knoten["@graph"], tiefe + 1);
  jsonld(knoten.mainEntity, tiefe + 1);
}
for (const skript of document.querySelectorAll('script[type="application/ld+json"]')) {
  try { jsonld(JSON.parse(skript.textContent), 0); } catch (fehler) {}
}
const zeit = document.querySelector("article time[datetime], main time[datetime], header time[datetime]");
if (zeit) merken(veroeffentlicht, zeit.getAttribute("datetime"));
// Für ein sichtbares Datum: der Anfang der Seite, so wie man sie liest.
const kopf = text(document.querySelector("main, [role=main], article") || document.body, true).slice(0, 3000);

let haupt = "";
try {
  const artikel = new Readability(document.cloneNode(true), { charThreshold: 200 }).parse();
  if (artikel && artikel.content) {
    const kiste = document.implementation.createHTMLDocument("").createElement("div");
    kiste.innerHTML = artikel.content;
    haupt = text(kiste, false);
  }
} catch (fehler) {}
// Seiten ohne richtigen Artikel, etwa Tabellen oder Startseiten.
if (haupt.length < 400) {
  const alles = text(document.querySelector("main, [role=main]") || document.body, true);
  if (alles.length > haupt.length) haupt = alles;
}
return { titel: document.title || "", text: haupt.slice(0, 60000), geaendert, veroeffentlicht, kopf };
