// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Rechnet mit der für Mac Catalyst umgekennzeichneten Bibliothek ein paar Wörter mit einem
// winzigen Modell: läuft sie dort überhaupt, auch auf der Grafikeinheit?
#include <llama/llama.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv) {
  if (argc < 3) return 2;
  llama_backend_init();
  struct llama_model_params mp = llama_model_default_params();
  mp.n_gpu_layers = atoi(argv[2]);
  struct llama_model *modell = llama_model_load_from_file(argv[1], mp);
  if (!modell) return 1;
  struct llama_context_params cp = llama_context_default_params();
  cp.n_ctx = 256;
  struct llama_context *lauf = llama_init_from_model(modell, cp);
  if (!lauf) return 1;
  const struct llama_vocab *woerter = llama_model_get_vocab(modell);
  const char *anfang = "Once upon a time";
  llama_token token[64];
  int n = llama_tokenize(woerter, anfang, (int)strlen(anfang), token, 64, true, false);
  if (n <= 0) return 1;
  struct llama_sampler *ziehen = llama_sampler_chain_init(llama_sampler_chain_default_params());
  llama_sampler_chain_add(ziehen, llama_sampler_init_greedy());
  struct llama_batch stapel = llama_batch_get_one(token, n);
  llama_token neu;
  int anzahl = 0;
  printf("%s", anfang);
  for (; anzahl < 40; anzahl++) {
    if (llama_decode(lauf, stapel)) return 1;
    neu = llama_sampler_sample(ziehen, lauf, -1);
    if (llama_vocab_is_eog(woerter, neu)) break;
    char teil[64];
    int laenge = llama_token_to_piece(woerter, neu, teil, sizeof teil, 0, false);
    if (laenge > 0) fwrite(teil, 1, (size_t)laenge, stdout);
    stapel = llama_batch_get_one(&neu, 1);
  }
  printf("\nOK: %d Wörter gerechnet, Grafikeinheit möglich: %d\n", anzahl, llama_supports_gpu_offload());
  llama_free(lauf);
  llama_model_free(modell);
  return anzahl > 0 ? 0 : 1;
}
