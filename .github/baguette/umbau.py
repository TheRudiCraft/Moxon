# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileComment: Vorübergehend. Baut Baguettotron-MoE zu einer GGUF-Datei um.
#
# llama.cpp kennt das Modell nicht. Es ist wie Mixtral gebaut, gewichtet den gewählten Experten aber mit
# seiner rohen Wahrscheinlichkeit. So rechnet in llama.cpp die Bauart qwen2moe. Die will zusätzlich einen
# gemeinsamen Experten, den bekommt sie mit lauter Nullen, er trägt also nichts bei.
import json, sys
from pathlib import Path

llama, ordner, ziel, form = sys.argv[1:5]
sys.path[:0] = [llama, llama + "/gguf-py"]

import torch, gguf, transformers
from conversion.base import TextModel

transformers.AutoTokenizer.from_pretrained = lambda pfad, *a, **k: transformers.PreTrainedTokenizerFast.from_pretrained(pfad)
T = gguf.MODEL_TENSOR
GEMEINSAM = 32


class Baguette(TextModel):
    model_arch = gguf.MODEL_ARCH.QWEN2MOE
    experten: dict = {}

    def set_vocab(self):
        self._set_vocab_gpt2()

    def get_vocab_base_pre(self, tokenizer):
        # Dieselbe Zerlegung wie bei Llama 3.
        return "llama-bpe"

    def set_gguf_parameters(self):
        super().set_gguf_parameters()
        self.gguf_writer.add_expert_feed_forward_length(self.hparams["intermediate_size"])
        self.gguf_writer.add_expert_shared_feed_forward_length(GEMEINSAM)

    def modify_tensors(self, data_torch, name, bid):
        # Die Gewichte heißen ...experts.<Nummer>.<w1|w2|w3>.weight.
        if ".experts." in name:
            teile = name.split(".")
            schicht = self.experten.setdefault(bid, {})
            schicht[(int(teile[-3]), teile[-2])] = data_torch
            anzahl = self.hparams["num_local_experts"]
            if len(schicht) == anzahl * 3:
                for w, art in (("w1", T.FFN_GATE_EXP), ("w2", T.FFN_DOWN_EXP), ("w3", T.FFN_UP_EXP)):
                    yield self.format_tensor_name(art, bid), torch.stack([schicht[(x, w)] for x in range(anzahl)])
                del self.experten[bid]
            return
        if name.endswith(".gate.weight"):
            yield self.format_tensor_name(T.FFN_GATE_INP, bid), data_torch
            return
        yield from super().modify_tensors(data_torch, name, bid)

    def generate_extra_tensors(self):
        breite = self.hparams["hidden_size"]
        for b in range(self.block_count):
            # Nicht null: llama.cpp rechnet die Sigmoidfunktion als silu(x) / x, bei x = 0 gäbe das NaN.
            yield self.format_tensor_name(T.FFN_GATE_INP_SHEXP, b), torch.ones(breite)
            yield self.format_tensor_name(T.FFN_GATE_SHEXP, b), torch.zeros(GEMEINSAM, breite)
            yield self.format_tensor_name(T.FFN_DOWN_SHEXP, b), torch.zeros(breite, GEMEINSAM)
            yield self.format_tensor_name(T.FFN_UP_SHEXP, b), torch.zeros(GEMEINSAM, breite)


ordner = Path(ordner)
for datei, neu in (
    ("config.json", {"auto_map": None, "architectures": ["Qwen2MoeForCausalLM"]}),
    ("tokenizer_config.json", {"tokenizer_class": "PreTrainedTokenizerFast"}),
):
    inhalt = json.loads((ordner / datei).read_text(encoding="utf-8")) | neu
    (ordner / datei).write_text(json.dumps({k: v for k, v in inhalt.items() if v is not None}), encoding="utf-8")

art = {"bf16": gguf.LlamaFileType.MOSTLY_BF16, "q8_0": gguf.LlamaFileType.MOSTLY_Q8_0}[form]
with torch.inference_mode():
    modell = Baguette(ordner, art, Path(ziel), model_name="Baguettotron MoE")
    modell.write()
assert not modell.experten, f"Unvollständige Schichten: {sorted(modell.experten)}"
