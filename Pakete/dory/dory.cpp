// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

#include "dory.h"

#include <cstdio>
#include <cstring>
#include <string>

#include "llama.h"

struct dory {
  llama_model *modell = nullptr;
  llama_context *rahmen = nullptr;
  const llama_vocab *woerter = nullptr;
  llama_sampler *auswahl = nullptr;
};

namespace {
// Die letzte Fehlermeldung von llama.cpp, für die Anzeige, wenn das Laden scheitert.
std::string letzter_fehler;

void protokoll(ggml_log_level stufe, const char *text, void *) {
  if (stufe == GGML_LOG_LEVEL_ERROR) letzter_fehler = text;
}
}  // namespace

dory *dory_oeffnen(
  const char *pfad, int kontext, int durchlaeufe, int kerne, bool gpu, char *fehler, int fehler_platz) {
  llama_log_set(protokoll, nullptr);
  llama_backend_init();
  letzter_fehler.clear();

  llama_model_params mp = llama_model_default_params();
  mp.n_gpu_layers = gpu ? 999 : 0;
  // Wie oft der mittlere Block läuft, 1 bis 4. Steht sonst in der Datei.
  llama_model_kv_override aendern[2] = {};
  std::snprintf(aendern[0].key, sizeof(aendern[0].key), "dory2.num_loops");
  aendern[0].tag = LLAMA_KV_OVERRIDE_TYPE_INT;
  aendern[0].val_i64 = durchlaeufe;
  mp.kv_overrides = aendern;

  llama_model *modell = llama_model_load_from_file(pfad, mp);
  llama_context *rahmen = nullptr;
  if (modell) {
    llama_context_params cp = llama_context_default_params();
    cp.n_ctx = kontext;
    cp.n_batch = 512;
    cp.n_ubatch = 512;
    cp.n_threads = kerne;
    cp.n_threads_batch = kerne;
    if (!gpu) {
      cp.offload_kqv = false;
      cp.op_offload = false;
    }
    rahmen = llama_init_from_model(modell, cp);
  }
  if (!rahmen) {
    if (modell) llama_model_free(modell);
    if (fehler && fehler_platz > 0) std::snprintf(fehler, fehler_platz, "%s", letzter_fehler.c_str());
    return nullptr;
  }
  dory *d = new dory;
  d->modell = modell;
  d->rahmen = rahmen;
  d->woerter = llama_model_get_vocab(modell);
  return d;
}

void dory_schliessen(dory *d) {
  if (!d) return;
  if (d->auswahl) llama_sampler_free(d->auswahl);
  llama_free(d->rahmen);
  llama_model_free(d->modell);
  delete d;
}

int dory_zerlegen(dory *d, const char *text, int laenge, bool spezial, int32_t *token, int platz) {
  return llama_tokenize(d->woerter, text, laenge, token, platz, false, spezial);
}

int32_t dory_anfang(dory *d) {
  return llama_vocab_get_add_bos(d->woerter) ? llama_vocab_bos(d->woerter) : -1;
}

int dory_stueck(dory *d, int32_t token, char *puffer, int platz) {
  int n = llama_token_to_piece(d->woerter, token, puffer, platz, 0, false);
  return n < 0 ? 0 : n;
}

bool dory_ist_ende(dory *d, int32_t token) { return llama_vocab_is_eog(d->woerter, token); }

void dory_leeren(dory *d) { llama_memory_clear(llama_get_memory(d->rahmen), true); }

int dory_lesen(dory *d, const int32_t *token, int anzahl) {
  for (int anfang = 0; anfang < anzahl; anfang += 512) {
    int teil = anzahl - anfang < 512 ? anzahl - anfang : 512;
    llama_batch batch = llama_batch_get_one(const_cast<int32_t *>(token) + anfang, teil);
    int status = llama_decode(d->rahmen, batch);
    if (status != 0) return status;
  }
  return 0;
}

void dory_auswahl(dory *d, float temperatur, float top_p, int top_k, uint32_t seed) {
  if (d->auswahl) llama_sampler_free(d->auswahl);
  d->auswahl = llama_sampler_chain_init(llama_sampler_chain_default_params());
  llama_sampler_chain_add(d->auswahl, llama_sampler_init_top_k(top_k));
  llama_sampler_chain_add(d->auswahl, llama_sampler_init_top_p(top_p, 1));
  llama_sampler_chain_add(d->auswahl, llama_sampler_init_temp(temperatur));
  llama_sampler_chain_add(d->auswahl, llama_sampler_init_dist(seed));
}

int32_t dory_ziehen(dory *d) { return llama_sampler_sample(d->auswahl, d->rahmen, -1); }
