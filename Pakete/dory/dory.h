// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Schmale Tür zu einem zweiten llama.cpp (MIT), das Nemotron Dory 2.0 rechnen kann, siehe bauen.sh.
// Nur diese Namen sind von außen sichtbar, so stört es das llama.cpp der anderen Modelle nicht.
#pragma once
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct dory dory;

// Lädt die GGUF-Datei. NULL, wenn das nicht geht, der Grund steht dann in `fehler`.
dory *dory_oeffnen(
  const char *pfad, int kontext, int durchlaeufe, int kerne, bool gpu, char *fehler, int fehler_platz);
void dory_schliessen(dory *d);

// Gibt die Zahl der Token zurück, eine negative, wenn `platz` nicht reicht. Mit `spezial` werden
// Steuerzeichen wie <|im_start|> als ein Zeichen gelesen.
int dory_zerlegen(dory *d, const char *text, int laenge, bool spezial, int32_t *token, int platz);
// Das Anfangszeichen, falls das Modell eines voranstellt, sonst -1.
int32_t dory_anfang(dory *d);
// Die Bytes eines Tokens, Steuerzeichen bleiben leer.
int dory_stueck(dory *d, int32_t token, char *puffer, int platz);
bool dory_ist_ende(dory *d, int32_t token);

// Vergisst alles Gelesene.
void dory_leeren(dory *d);
// Liest hinter das schon Gelesene. 0 heißt geklappt.
int dory_lesen(dory *d, const int32_t *token, int anzahl);
// Wie gezogen wird, gilt für die nächste Antwort.
void dory_auswahl(dory *d, float temperatur, float top_p, int top_k, uint32_t seed);
// Wählt das nächste Token, nach dory_lesen.
int32_t dory_ziehen(dory *d);

#ifdef __cplusplus
}
#endif
